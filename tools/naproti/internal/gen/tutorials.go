package gen

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"

	"gopkg.in/yaml.v3"
)

type tutorialFile struct {
	Guide string `yaml:"guide"`
	Steps []struct {
		Say       string         `yaml:"say"`
		Setup     map[string]any `yaml:"setup"`
		Demo      map[string]any `yaml:"demo"`
		Expect    map[string]any `yaml:"expect"`
		Highlight string         `yaml:"highlight"`
	} `yaml:"steps"`
}

// Tutorials writes every content/games/<id>/tutorial.yaml as Dart constants
// (packages/shared_gen/lib/src/tutorials.g.dart). Each `say` must be a key of i18n/en.json.
func Tutorials(o *Output, gamesDir, i18nDir string) error {
	files, err := filepath.Glob(filepath.Join(o.Root, gamesDir, "*", "tutorial.yaml"))
	if err != nil {
		return err
	}
	sort.Strings(files)
	keys, err := i18nKeys(filepath.Join(o.Root, i18nDir, "en.json"))
	if err != nil {
		return err
	}
	var d strings.Builder
	d.WriteString(Header("//", gamesDir+"/*/tutorial.yaml"))
	d.WriteString(`
import 'i18n.g.dart';

/// One step of a guide tutorial (NAPROTI_PLAN 8.1): what the guide says, an optional new position, a move the
/// guide shows, a move the player must make, and whether legal targets light up. Maps are game-specific.
class TutorialStep {
  const TutorialStep({
    required this.say,
    this.setup = const {},
    this.demo = const {},
    this.expect = const {},
    this.highlight = '',
  });

  final MessageKey say;
  final Map<String, Object> setup, demo, expect;
  final String highlight;
}

class TutorialScript {
  const TutorialScript(this.guide, this.steps);

  final String guide;
  final List<TutorialStep> steps;
}

/// Tutorials by game id.
const tutorials = <String, TutorialScript>{
`)
	for _, f := range files {
		id := filepath.Base(filepath.Dir(f))
		raw, err := os.ReadFile(f)
		if err != nil {
			return err
		}
		var t tutorialFile
		if err := yaml.Unmarshal(raw, &t); err != nil {
			return fmt.Errorf("%s: %w", f, err)
		}
		fmt.Fprintf(&d, "  '%s': TutorialScript('%s', [\n", id, t.Guide)
		for i, s := range t.Steps {
			if !keys[s.Say] {
				return fmt.Errorf("%s step %d: say %q is not in i18n/en.json", f, i+1, s.Say)
			}
			args := []string{"say: MessageKey." + Field(s.Say)}
			for _, m := range []struct {
				name string
				v    map[string]any
			}{{"setup", s.Setup}, {"demo", s.Demo}, {"expect", s.Expect}} {
				if len(m.v) > 0 {
					args = append(args, m.name+": "+dartLiteral(m.v))
				}
			}
			if s.Highlight != "" {
				args = append(args, fmt.Sprintf("highlight: '%s'", s.Highlight))
			}
			fmt.Fprintf(&d, "    TutorialStep(%s),\n", strings.Join(args, ", "))
		}
		d.WriteString("  ]),\n")
	}
	d.WriteString("};\n")
	o.Add("packages/shared_gen/lib/src/tutorials.g.dart", []byte(d.String()))
	return nil
}

func i18nKeys(path string) (map[string]bool, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	var m map[string]any
	if err := json.Unmarshal(raw, &m); err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	out := map[string]bool{}
	for k := range m {
		out[k] = true
	}
	return out, nil
}

// dartLiteral writes a YAML value as a Dart const literal (maps with sorted keys).
func dartLiteral(v any) string {
	switch x := v.(type) {
	case map[string]any:
		keys := make([]string, 0, len(x))
		for k := range x {
			keys = append(keys, k)
		}
		sort.Strings(keys)
		parts := make([]string, len(keys))
		for i, k := range keys {
			parts[i] = fmt.Sprintf("'%s': %s", k, dartLiteral(x[k]))
		}
		return "{" + strings.Join(parts, ", ") + "}"
	case []any:
		parts := make([]string, len(x))
		for i, e := range x {
			parts[i] = dartLiteral(e)
		}
		return "[" + strings.Join(parts, ", ") + "]"
	case string:
		return "'" + strings.ReplaceAll(x, "'", "\\'") + "'"
	case bool:
		return fmt.Sprint(x)
	case int:
		return fmt.Sprint(x)
	case float64:
		return fmt.Sprint(x)
	case nil:
		return "''"
	}
	return fmt.Sprintf("'%v'", v)
}
