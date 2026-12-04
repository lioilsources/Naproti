package gen

import (
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"

	"gopkg.in/yaml.v3"
)

// eventTypes are the GameEventType names of packages/table_api (contract v2, NAPROTI_PLAN 6.2).
var eventTypes = map[string]bool{
	"moved": true, "captured": true, "promoted": true, "blocked": true, "threatened": true, "scored": true,
	"missed": true, "rolled": true, "matched": true, "mismatched": true, "bluffCalled": true, "streak": true,
	"comeback": true, "nearWin": true, "turnPassed": true, "idle": true, "won": true, "lost": true, "draw": true,
}

// commentCounts is one block of comment lines: event label → number of lines.
type commentCounts map[string]int

// labels returns the labels in a stable order after checking each one.
func (c commentCounts) labels(where string) ([]string, error) {
	out := make([]string, 0, len(c))
	for l, n := range c {
		base, _, _ := strings.Cut(l, ".")
		if !eventTypes[base] {
			return nil, fmt.Errorf("%s: %q is not a GameEventType", where, l)
		}
		if n < 1 {
			return nil, fmt.Errorf("%s: %q needs at least one line", where, l)
		}
		out = append(out, l)
	}
	sort.Strings(out)
	return out, nil
}

// commentKey is the i18n key of line n of label: guide_sova + rolled.special + 2 → guide_sova_rolled_special_2.
func commentKey(prefix, label string, n int) string {
	return fmt.Sprintf("%s_%s_%d", prefix, strings.ReplaceAll(label, ".", "_"), n)
}

// writeComments writes one `{'label': [MessageKey.…], …}` map and checks every key against i18n.
func writeComments(d *strings.Builder, where, prefix string, c commentCounts, keys map[string]bool) error {
	labels, err := c.labels(where)
	if err != nil {
		return err
	}
	d.WriteString("{\n")
	for _, l := range labels {
		refs := make([]string, c[l])
		for i := range refs {
			k := commentKey(prefix, l, i+1)
			if !keys[k] {
				return fmt.Errorf("%s: %s is not in i18n/en.json", where, k)
			}
			refs[i] = "MessageKey." + Field(k)
		}
		fmt.Fprintf(d, "    '%s': [%s],\n", l, strings.Join(refs, ", "))
	}
	d.WriteString("  },\n")
	return nil
}

// Guides writes the guide comment pools (content/guides.yaml) and the games' own lines
// (content/games/<id>/comments.yaml) as Dart constants (packages/shared_gen/lib/src/guides.g.dart).
// Every guide of the catalog needs a pool; every line must be a key of i18n/en.json.
func Guides(o *Output, path, catalog, gamesDir, i18nDir string) error {
	var cat struct {
		Guides []string `yaml:"guides"`
		Games  []struct {
			ID string `yaml:"id"`
		} `yaml:"games"`
	}
	raw, err := os.ReadFile(filepath.Join(o.Root, catalog))
	if err != nil {
		return err
	}
	if err := yaml.Unmarshal(raw, &cat); err != nil {
		return fmt.Errorf("%s: %w", catalog, err)
	}
	games := map[string]bool{}
	for _, g := range cat.Games {
		games[g.ID] = true
	}
	raw, err = os.ReadFile(filepath.Join(o.Root, path))
	if err != nil {
		return err
	}
	var file struct {
		Pools map[string]commentCounts `yaml:"pools"`
	}
	if err := yaml.Unmarshal(raw, &file); err != nil {
		return fmt.Errorf("%s: %w", path, err)
	}
	keys, err := i18nKeys(filepath.Join(o.Root, i18nDir, "en.json"))
	if err != nil {
		return err
	}
	for g := range file.Pools {
		if !contains(cat.Guides, g) {
			return fmt.Errorf("%s: %q is not a guide of %s", path, g, catalog)
		}
	}
	var d strings.Builder
	d.WriteString(Header("//", path+" and "+gamesDir+"/*/comments.yaml"))
	d.WriteString(`
import 'i18n.g.dart';
import 'ids.g.dart';

/// Comment lines of each guide's pool by event label (NAPROTI_PLAN 8.3, specs/guides.md). A label is a
/// GameEventType name, optionally with the event detail or the rules seat: ` + "`rolled.special`, `won.a`" + `.
const guidePools = <GuideId, Map<String, List<MessageKey>>>{
`)
	for _, g := range cat.Guides {
		pool, ok := file.Pools[g]
		if !ok {
			return fmt.Errorf("%s: guide %q has no pool", path, g)
		}
		fmt.Fprintf(&d, "  GuideId.%s: ", Field(g))
		if err := writeComments(&d, path+" "+g, "guide_"+g, pool, keys); err != nil {
			return err
		}
	}
	d.WriteString("};\n\n/// A game's own comment lines on top of its guide's pool (content/games/<id>/comments.yaml).\n")
	d.WriteString("const gameComments = <GameId, Map<String, List<MessageKey>>>{\n")
	files, err := filepath.Glob(filepath.Join(o.Root, gamesDir, "*", "comments.yaml"))
	if err != nil {
		return err
	}
	sort.Strings(files)
	for _, f := range files {
		id := filepath.Base(filepath.Dir(f))
		rel, _ := filepath.Rel(o.Root, f)
		if !games[id] {
			return fmt.Errorf("%s: %q is not a game of %s", rel, id, catalog)
		}
		b, err := os.ReadFile(f)
		if err != nil {
			return err
		}
		var c commentCounts
		if err := yaml.Unmarshal(b, &c); err != nil {
			return fmt.Errorf("%s: %w", rel, err)
		}
		fmt.Fprintf(&d, "  GameId.%s: ", Field(id))
		if err := writeComments(&d, rel, id+"_comment", c, keys); err != nil {
			return err
		}
	}
	d.WriteString("};\n")
	o.Add("packages/shared_gen/lib/src/guides.g.dart", []byte(d.String()))
	return nil
}

func contains(xs []string, x string) bool {
	for _, v := range xs {
		if v == x {
			return true
		}
	}
	return false
}
