package gen

import (
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"

	"gopkg.in/yaml.v3"
)

// reactionSpec is one role's cue in content/reactions.yaml (NAPROTI_PLAN 7.3).
type reactionSpec struct {
	Clip    string   `yaml:"clip"`
	Then    string   `yaml:"then"`
	Bubble  string   `yaml:"bubble"`
	Bubbles []string `yaml:"bubbles"`
	Babble  bool     `yaml:"babble"`
	Sfx     string   `yaml:"sfx"`
	Line    string   `yaml:"line"`
	Chance  *int     `yaml:"chance"`
	Max     int      `yaml:"max"`
}

// Reactions writes the reaction table as Dart constants (packages/shared_gen/lib/src/reactions.g.dart).
func Reactions(o *Output, path string) error {
	raw, err := os.ReadFile(filepath.Join(o.Root, path))
	if err != nil {
		return err
	}
	var rows map[string]map[string]yaml.Node
	if err := yaml.Unmarshal(raw, &rows); err != nil {
		return fmt.Errorf("%s: %w", path, err)
	}
	var d strings.Builder
	d.WriteString(Header("//", path))
	d.WriteString(`
/// What one figure (or the guide) does for an event (NAPROTI_PLAN 7.3). Empty strings mean "nothing".
class ReactionSpec {
  const ReactionSpec({
    this.clip = '',
    this.then = '',
    this.bubble = '',
    this.bubbles = const [],
    this.babble = false,
    this.sfx = '',
    this.line = '',
    this.chance = 100,
    this.max = 0,
  });

  final String clip, then, bubble, sfx, line;
  final List<String> bubbles;
  final bool babble;

  /// Percent chance (guide lines); 100 = always.
  final int chance;

  /// Most figures of the role that react; 0 = all.
  final int max;
}

/// One event row: its priority and the cue per role (actor, victim, team_of_actor, team_of_victim, guide,
/// pair_adjacent).
class ReactionRow {
  const ReactionRow(this.priority, this.roles);

  final int priority;
  final Map<String, ReactionSpec> roles;
}

/// content/reactions.yaml keyed by the event type name.
const reactionTable = <String, ReactionRow>{
`)
	events := make([]string, 0, len(rows))
	for k := range rows {
		events = append(events, k)
	}
	sort.Strings(events)
	for _, ev := range events {
		row := rows[ev]
		pn, ok := row["priority"]
		if !ok {
			return fmt.Errorf("%s: %s has no priority", path, ev)
		}
		var priority int
		if err := pn.Decode(&priority); err != nil {
			return fmt.Errorf("%s: %s.priority: %w", path, ev, err)
		}
		fmt.Fprintf(&d, "  '%s': ReactionRow(%d, {\n", ev, priority)
		roles := make([]string, 0, len(row))
		for k := range row {
			if k != "priority" {
				roles = append(roles, k)
			}
		}
		sort.Strings(roles)
		for _, role := range roles {
			n := row[role]
			var s reactionSpec
			if err := n.Decode(&s); err != nil {
				return fmt.Errorf("%s: %s.%s: %w", path, ev, role, err)
			}
			var args []string
			str := func(name, v string) {
				if v != "" {
					args = append(args, fmt.Sprintf("%s: '%s'", name, v))
				}
			}
			str("clip", s.Clip)
			str("then", s.Then)
			str("bubble", s.Bubble)
			if len(s.Bubbles) > 0 {
				q := make([]string, len(s.Bubbles))
				for i, b := range s.Bubbles {
					q[i] = "'" + b + "'"
				}
				args = append(args, "bubbles: ["+strings.Join(q, ", ")+"]")
			}
			if s.Babble {
				args = append(args, "babble: true")
			}
			str("sfx", s.Sfx)
			str("line", s.Line)
			if s.Chance != nil {
				args = append(args, fmt.Sprintf("chance: %d", *s.Chance))
			}
			if s.Max > 0 {
				args = append(args, fmt.Sprintf("max: %d", s.Max))
			}
			fmt.Fprintf(&d, "    '%s': ReactionSpec(%s),\n", role, strings.Join(args, ", "))
		}
		d.WriteString("  }),\n")
	}
	d.WriteString("};\n")
	o.Add("packages/shared_gen/lib/src/reactions.g.dart", []byte(d.String()))
	return nil
}
