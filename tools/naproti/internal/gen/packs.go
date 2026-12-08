package gen

import (
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"gopkg.in/yaml.v3"
)

var (
	packName = regexp.MustCompile(`^pack-[a-z0-9_]+(-[a-z0-9_]+)*$`)
	sha256Re = regexp.MustCompile(`^[0-9a-f]{64}$`)
)

// Packs embeds packs.lock in the app (specs/pack.md, Stahování): the download URL template and every released
// pack's sha256 and size (packages/shared_gen/lib/src/packs.g.dart).
func Packs(o *Output, path string) error {
	raw, err := os.ReadFile(filepath.Join(o.Root, path))
	if err != nil {
		return err
	}
	var lock struct {
		URL   string `yaml:"url"`
		Packs map[string]struct {
			Sha256 string `yaml:"sha256"`
			Bytes  int64  `yaml:"bytes"`
		} `yaml:"packs"`
	}
	if err := yaml.Unmarshal(raw, &lock); err != nil {
		return fmt.Errorf("%s: %w", path, err)
	}
	if !strings.HasPrefix(lock.URL, "https://") || !strings.Contains(lock.URL, "{name}") {
		return fmt.Errorf("%s: url must be an https template with {name}", path)
	}
	maxBytes, err := packMaxBytes(o.Root)
	if err != nil {
		return err
	}
	names := make([]string, 0, len(lock.Packs))
	for n, p := range lock.Packs {
		if !packName.MatchString(n) {
			return fmt.Errorf("%s: bad pack name %q", path, n)
		}
		if !sha256Re.MatchString(p.Sha256) || p.Bytes <= 0 {
			return fmt.Errorf("%s: %s needs a hex sha256 and bytes > 0", path, n)
		}
		if p.Bytes > maxBytes {
			return fmt.Errorf("%s: %s has %d bytes, over the pack limit of %d (content/qa.yaml budget_mb.max, 11.5)", path, n, p.Bytes, maxBytes)
		}
		names = append(names, n)
	}
	sort.Strings(names)
	var d strings.Builder
	d.WriteString(Header("//", path))
	d.WriteString("\n/// Download URL template of released packs: `{tag}` and `{name}` are filled in (specs/pack.md).\n")
	fmt.Fprintf(&d, "const String packsUrl = '%s';\n", lock.URL)
	d.WriteString("\n/// Released packs (packs.lock): name → sha256 and size of the zip in bytes.\n")
	d.WriteString("const Map<String, ({String sha256, int bytes})> packsLock = {\n")
	for _, n := range names {
		p := lock.Packs[n]
		fmt.Fprintf(&d, "  '%s': (sha256: '%s', bytes: %d),\n", n, p.Sha256, p.Bytes)
	}
	d.WriteString("};\n")
	o.Add("packages/shared_gen/lib/src/packs.g.dart", []byte(d.String()))
	return nil
}

// Barrel writes packages/shared_gen/lib/shared_gen.dart exporting every generated Dart source; run it last.
func Barrel(o *Output) {
	const src = "packages/shared_gen/lib/src/"
	var files []string
	for p := range o.Files {
		if strings.HasPrefix(p, src) && strings.HasSuffix(p, ".g.dart") {
			files = append(files, strings.TrimPrefix(p, "packages/shared_gen/lib/"))
		}
	}
	sort.Strings(files)
	var d strings.Builder
	d.WriteString("/// Generated from the shared layer (NAPROTI_PLAN R16): read game numbers, ids, colours and texts\n")
	d.WriteString("/// only through this library. Regenerate with `naproti gen`.\nlibrary;\n\n")
	for _, f := range files {
		fmt.Fprintf(&d, "export '%s';\n", f)
	}
	o.Add("packages/shared_gen/lib/shared_gen.dart", []byte(d.String()))
}

// packMaxBytes is the hard size limit of one released pack: content/qa.yaml → budget_mb.max (11.5),
// in the same MB (10^6 bytes) that `naproti art pack` reports.
func packMaxBytes(root string) (int64, error) {
	raw, err := os.ReadFile(filepath.Join(root, "content", "qa.yaml"))
	if err != nil {
		return 0, err
	}
	var qa struct {
		Budget map[string]float64 `yaml:"budget_mb"`
	}
	if err := yaml.Unmarshal(raw, &qa); err != nil {
		return 0, fmt.Errorf("content/qa.yaml: %w", err)
	}
	mb, ok := qa.Budget["max"]
	if !ok || mb <= 0 {
		return 0, fmt.Errorf("content/qa.yaml: budget_mb.max must be set")
	}
	return int64(mb * 1e6), nil
}
