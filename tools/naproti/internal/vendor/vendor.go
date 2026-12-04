// Package vendor copies rules, specs, vectors and tuning of GTT games into this repo (NAPROTI_PLAN 6.3).
//
// Files are read from a GTT checkout at a fixed commit with `git show`, so the checkout's working
// tree is never touched. Every copied file is listed in VENDORED.md with its sha256.
package vendor

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"log/slog"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"gopkg.in/yaml.v3"

	"naproti/internal/repo"
)

// Source reads files of a git checkout at one commit.
type Source struct {
	Dir, Commit string
}

func (s Source) git(args ...string) ([]byte, error) {
	cmd := exec.Command("git", append([]string{"-C", s.Dir}, args...)...)
	var stderr bytes.Buffer
	cmd.Stderr = &stderr
	out, err := cmd.Output()
	if err != nil {
		return nil, fmt.Errorf("git %s: %w: %s", strings.Join(args, " "), err, strings.TrimSpace(stderr.String()))
	}
	return out, nil
}

// Read returns the file at path in the commit.
func (s Source) Read(path string) ([]byte, error) { return s.git("show", s.Commit+":"+path) }

// List returns every file under dir in the commit.
func (s Source) List(dir string) ([]string, error) {
	out, err := s.git("ls-tree", "-r", "--name-only", s.Commit, dir)
	if err != nil {
		return nil, err
	}
	var files []string
	for _, l := range strings.Split(strings.TrimSpace(string(out)), "\n") {
		if l != "" {
			files = append(files, l)
		}
	}
	return files, nil
}

// FullCommit resolves the commit to its full hash.
func (s Source) FullCommit() (string, error) {
	out, err := s.git("rev-parse", s.Commit+"^{commit}")
	return strings.TrimSpace(string(out)), err
}

// Entry is one vendored file.
type Entry struct {
	From, To, SHA256 string
}

// Plan maps GTT files to their place here. Pure, so it can be tested without git.
type Plan struct {
	Entries []Entry
	// Tuning blocks to copy: GTT minigames.<id> → games.<id>.
	TuningIDs []string
}

// Shared packages copied unchanged. Tests and tools of rules_core read GTT's parity.yaml, so they stay
// behind; table_api has its own vector support (NAPROTI_PLAN 6.3).
var sharedPackages = map[string][]string{
	"packages/rules_core": {"test/", "bin/", "lib/vector_test_support.dart"},
	"packages/mg_physics": nil,
}

// Rewrites applied to a game's rules.dart and rules test after copying.
var dartRewrites = []struct {
	re   *regexp.Regexp
	with string
}{
	{regexp.MustCompile(`TuningMinigames`), "TuningGames"},
	{regexp.MustCompile(`\btuning\.minigames\.`), "tuning.games."},
	{regexp.MustCompile(`package:mg_(\w+)/mg_(\w+)\.dart`), "package:tg_$1/tg_$2.dart"},
	// Shared GTT packages keep their names (they are vendored as they are).
	{regexp.MustCompile(`package:tg_physics/tg_physics\.dart`), "package:mg_physics/mg_physics.dart"},
}

// GTT's rules tests end with a vector check gated by GTT's parity.yaml; here the vectors run through
// the contract v2 adapter instead (test/vectors_test.dart), so the block and its imports go.
var testDrops = []*regexp.Regexp{
	regexp.MustCompile(`(?s)\n  final vectors = File\('\$repoRoot/vectors/\w+\.json'\)\.existsSync\(\);\n  test\(\n.*?\n  \);\n`),
}

// After the drops a test may still read files (tuning) from the repo root: then it keeps `dart:io` and takes
// `repoRoot` from table_api; otherwise both imports go.
const (
	ioImport       = "import 'dart:io';\n"
	gttSupport     = "import 'package:rules_core/vector_test_support.dart';\n"
	naprotiSupport = "import 'package:table_api/vector_test_support.dart' show repoRoot;\n"
)

func fixTestImports(s string) string {
	if !strings.Contains(s, "File(") {
		s = strings.Replace(s, ioImport, "", 1)
	}
	if strings.Contains(strings.Replace(s, gttSupport, "", 1), "repoRoot") {
		return strings.Replace(s, gttSupport, naprotiSupport, 1)
	}
	return strings.Replace(s, gttSupport, "", 1)
}

// Build lists the files for the shared packages and the given game ids.
func Build(src Source, ids []string) (*Plan, error) {
	p := &Plan{}
	keys := make([]string, 0, len(sharedPackages))
	for k := range sharedPackages {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	for _, dir := range keys {
		files, err := src.List(dir)
		if err != nil {
			return nil, err
		}
	file:
		for _, f := range files {
			rel := strings.TrimPrefix(f, dir+"/")
			for _, skip := range sharedPackages[dir] {
				if strings.HasPrefix(rel, skip) {
					continue file
				}
			}
			p.Entries = append(p.Entries, Entry{From: f, To: f})
		}
	}
	p.Entries = append(p.Entries,
		Entry{From: "specs/prng.md", To: "specs/prng.md"},
		Entry{From: "vectors/prng.json", To: "vectors/prng.json"},
		Entry{From: "specs/minigames/README.md", To: "specs/games/README.gtt.md"},
		Entry{From: "specs/minigames/fyzika.md", To: "specs/games/fyzika.gtt.md"},
	)
	for _, id := range ids {
		p.Entries = append(p.Entries,
			Entry{From: "packages/mg_" + id + "/lib/src/rules.dart", To: "packages/tg_" + id + "/lib/src/rules.dart"},
			Entry{From: "packages/mg_" + id + "/test/rules_test.dart", To: "packages/tg_" + id + "/test/gtt_rules_test.dart"},
			Entry{From: "specs/minigames/" + id + ".md", To: "specs/games/" + id + ".gtt.md"},
			Entry{From: "vectors/" + id + ".json", To: "vectors/gtt/" + id + ".json"},
		)
		p.TuningIDs = append(p.TuningIDs, id)
	}
	return p, nil
}

// Rewrite adapts a copied file to this repo; only game Dart files change.
func Rewrite(e Entry, b []byte) []byte {
	if !strings.HasPrefix(e.To, "packages/tg_") || !strings.HasSuffix(e.To, ".dart") {
		return b
	}
	s := string(b)
	if strings.Contains(e.To, "/test/") {
		for _, re := range testDrops {
			s = re.ReplaceAllString(s, "")
		}
		s = fixTestImports(s)
	}
	for _, r := range dartRewrites {
		s = r.re.ReplaceAllString(s, r.with)
	}
	return []byte(s)
}

// Run copies everything in the plan into root and writes VENDORED.md. Games already listed in VENDORED.md
// are vendored again with the new ones, so the manifest always covers every vendored game.
func Run(root string, src Source, ids []string) error {
	ids = WithVendored(root, ids)
	full, err := src.FullCommit()
	if err != nil {
		return err
	}
	p, err := Build(src, ids)
	if err != nil {
		return err
	}
	for i, e := range p.Entries {
		b, err := src.Read(e.From)
		if err != nil {
			return err
		}
		sum := sha256.Sum256(b)
		p.Entries[i].SHA256 = hex.EncodeToString(sum[:])
		dst := filepath.Join(root, e.To)
		if err := os.MkdirAll(filepath.Dir(dst), 0o755); err != nil {
			return err
		}
		if err := os.WriteFile(dst, Rewrite(e, b), 0o644); err != nil {
			return err
		}
	}
	gttTuning, err := src.Read("content/tuning.yaml")
	if err != nil {
		return err
	}
	if err := MergeTuning(filepath.Join(root, repo.Tuning), gttTuning, p.TuningIDs); err != nil {
		return err
	}
	md := Manifest(full, ids, p.Entries)
	if err := os.WriteFile(filepath.Join(root, repo.Vendored), []byte(md), 0o644); err != nil {
		return err
	}
	slog.Info("vendor", "commit", full[:7], "files", len(p.Entries), "games", strings.Join(ids, ","))
	return nil
}

// WithVendored returns the games listed on the "- Hry:" line of VENDORED.md followed by new ids, without duplicates.
func WithVendored(root string, ids []string) []string {
	var out []string
	seen := map[string]bool{}
	add := func(id string) {
		id = strings.TrimSpace(id)
		if id != "" && !seen[id] {
			seen[id] = true
			out = append(out, id)
		}
	}
	if b, err := os.ReadFile(filepath.Join(root, repo.Vendored)); err == nil {
		for _, line := range strings.Split(string(b), "\n") {
			if rest, ok := strings.CutPrefix(line, "- Hry: "); ok {
				for _, id := range strings.Split(rest, ",") {
					add(id)
				}
			}
		}
	}
	for _, id := range ids {
		add(id)
	}
	return out
}

// MergeTuning copies minigames.<id> of GTT's tuning into games.<id> of ours. GTT's keys replace ours; keys that
// only we have (UI timings, variants added here) stay.
func MergeTuning(path string, gtt []byte, ids []string) error {
	var src yaml.Node
	if err := yaml.Unmarshal(gtt, &src); err != nil {
		return fmt.Errorf("gtt tuning: %w", err)
	}
	mg := lookup(src.Content[0], "minigames")
	if mg == nil {
		return fmt.Errorf("gtt tuning: no minigames section")
	}
	b, err := os.ReadFile(path)
	if err != nil {
		return err
	}
	var dst yaml.Node
	if err := yaml.Unmarshal(b, &dst); err != nil {
		return fmt.Errorf("%s: %w", path, err)
	}
	games := lookup(dst.Content[0], "games")
	if games == nil {
		return fmt.Errorf("%s: add an empty `games:` mapping first", path)
	}
	for _, id := range ids {
		block := lookup(mg, id)
		if block == nil {
			return fmt.Errorf("gtt tuning: no minigames.%s", id)
		}
		if have := lookup(games, id); have != nil && have.Kind == yaml.MappingNode && block.Kind == yaml.MappingNode {
			for i := 0; i+1 < len(block.Content); i += 2 {
				set(have, block.Content[i].Value, block.Content[i+1])
			}
			continue
		}
		set(games, id, block)
	}
	var out bytes.Buffer
	enc := yaml.NewEncoder(&out)
	enc.SetIndent(2)
	if err := enc.Encode(&dst); err != nil {
		return err
	}
	return os.WriteFile(path, out.Bytes(), 0o644)
}

func lookup(m *yaml.Node, key string) *yaml.Node {
	if m == nil || m.Kind != yaml.MappingNode {
		return nil
	}
	for i := 0; i+1 < len(m.Content); i += 2 {
		if m.Content[i].Value == key {
			return m.Content[i+1]
		}
	}
	return nil
}

func set(m *yaml.Node, key string, v *yaml.Node) {
	if m.Kind != yaml.MappingNode {
		*m = yaml.Node{Kind: yaml.MappingNode, Tag: "!!map"}
	}
	m.Style = 0
	for i := 0; i+1 < len(m.Content); i += 2 {
		if m.Content[i].Value == key {
			m.Content[i+1] = v
			return
		}
	}
	m.Content = append(m.Content, &yaml.Node{Kind: yaml.ScalarNode, Tag: "!!str", Value: key}, v)
}

// Manifest renders VENDORED.md.
func Manifest(commit string, ids []string, entries []Entry) string {
	var b strings.Builder
	b.WriteString("# Převzato z GTT\n\nGENERATED by `naproti vendor`. Needitovat; postup v NAPROTI_PLAN 6.3.\n\n")
	fmt.Fprintf(&b, "- Zdroj: `lioilsources/GTT` @ `%s`\n", commit)
	fmt.Fprintf(&b, "- Hry: %s\n", strings.Join(ids, ", "))
	b.WriteString("- Úpravy po kopii: v `packages/tg_*` se `TuningMinigames*` přejmenuje na `TuningGames*` a importy `mg_<id>` na `tg_<id>` (kromě sdíleného `mg_physics`);\n")
	b.WriteString("  ladění `minigames.<id>` přejde do `games.<id>` v `content/tuning.yaml`. Ze `rules_core` se nepřebírá `test/`, `bin/`\n")
	b.WriteString("  ani `vector_test_support.dart` (čtou `parity.yaml` z GTT); náhrada je v `table_api`.\n\n")
	b.WriteString("| GTT | Tady | sha256 (zdroj) |\n|---|---|---|\n")
	for _, e := range entries {
		fmt.Fprintf(&b, "| `%s` | `%s` | `%s` |\n", e.From, e.To, e.SHA256[:16])
	}
	return b.String()
}
