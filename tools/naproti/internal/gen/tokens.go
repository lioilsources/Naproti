package gen

import (
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"

	"gopkg.in/yaml.v3"
)

// readOrdered parses JSON or YAML keeping key order (JSON is valid YAML).
func readOrdered(path string) (*yaml.Node, error) {
	b, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	var doc yaml.Node
	if err := yaml.Unmarshal(b, &doc); err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	if len(doc.Content) != 1 {
		return nil, fmt.Errorf("%s: empty document", path)
	}
	return doc.Content[0], nil
}

// colorARGB converts CSS hex (#RRGGBB or #RRGGBBAA) to 0xAARRGGBB.
func colorARGB(s string) (uint32, bool) {
	if !strings.HasPrefix(s, "#") || (len(s) != 7 && len(s) != 9) {
		return 0, false
	}
	v, err := strconv.ParseUint(s[1:], 16, 32)
	if err != nil {
		return 0, false
	}
	if len(s) == 7 {
		return 0xFF000000 | uint32(v), true
	}
	return uint32(v>>8) | uint32(v&0xFF)<<24, true
}

type token struct {
	path  []string
	node  *yaml.Node
	color bool
	// entries is set for a group marked "$map": true: a lookup table by key (e.g. car paints).
	entries [][2]string
}

// isMap reports whether a mapping node carries "$map": true.
func isMap(n *yaml.Node) bool {
	for i := 0; i+1 < len(n.Content); i += 2 {
		if n.Content[i].Value == "$map" && n.Content[i+1].Value == "true" {
			return true
		}
	}
	return false
}

func validColor(s string) bool {
	_, ok := colorARGB(s)
	return ok
}

func flattenTokens(n *yaml.Node, path []string, out *[]token) error {
	switch n.Kind {
	case yaml.MappingNode:
		if isMap(n) {
			t := token{path: path, node: n, color: path[0] == "color"}
			for i := 0; i+1 < len(n.Content); i += 2 {
				k, v := n.Content[i].Value, n.Content[i+1]
				if strings.HasPrefix(k, "$") {
					continue
				}
				if v.Kind != yaml.ScalarNode || (t.color && !validColor(v.Value)) {
					return fmt.Errorf("design tokens: %s.%s: %q is not a #RRGGBB(AA) colour", strings.Join(path, "."), k, v.Value)
				}
				t.entries = append(t.entries, [2]string{k, v.Value})
			}
			if !t.color {
				return fmt.Errorf("design tokens: %s: \"$map\" groups must be colours", strings.Join(path, "."))
			}
			*out = append(*out, t)
			return nil
		}
		for i := 0; i+1 < len(n.Content); i += 2 {
			k := n.Content[i].Value
			if strings.HasPrefix(k, "$") {
				continue
			}
			if err := flattenTokens(n.Content[i+1], append(append([]string{}, path...), k), out); err != nil {
				return err
			}
		}
	case yaml.SequenceNode, yaml.ScalarNode:
		t := token{path: path, node: n}
		probe := n
		if n.Kind == yaml.SequenceNode && len(n.Content) > 0 {
			probe = n.Content[0]
		}
		if path[0] == "color" {
			if _, ok := colorARGB(probe.Value); !ok {
				return fmt.Errorf("design tokens: %s: %q is not a #RRGGBB(AA) colour", strings.Join(path, "."), probe.Value)
			}
			t.color = true
		}
		*out = append(*out, t)
	}
	return nil
}

// Tokens generates Dart constants from design/tokens.json.
func Tokens(o *Output, src string) error {
	root, err := readOrdered(filepath.Join(o.Root, src))
	if err != nil {
		return err
	}
	var toks []token
	if err := flattenTokens(root, nil, &toks); err != nil {
		return err
	}
	var d strings.Builder
	d.WriteString(Header("//", src))
	d.WriteString("\n/// Design tokens. Colours are 0xAARRGGBB ints so pure-Dart code can carry them;\n/// wrap them in `Color(...)` in Flutter.\nabstract final class Tokens {\n")
	for _, t := range toks {
		name := Camel(strings.Join(t.path, "_"))
		switch {
		case t.entries != nil:
			var dv []string
			for _, e := range t.entries {
				c, _ := colorARGB(e[1])
				dv = append(dv, fmt.Sprintf("'%s': 0x%08X", e[0], c))
			}
			fmt.Fprintf(&d, "  static const Map<String, int> %s = {%s};\n", name, strings.Join(dv, ", "))
		case t.node.Kind == yaml.SequenceNode:
			var dv []string
			for _, it := range t.node.Content {
				if t.color {
					c, _ := colorARGB(it.Value)
					dv = append(dv, fmt.Sprintf("0x%08X", c))
				} else {
					dv = append(dv, it.Value)
				}
			}
			typ := "List<double>"
			if t.color {
				typ = "List<int>"
			}
			fmt.Fprintf(&d, "  static const %s %s = [%s];\n", typ, name, strings.Join(dv, ", "))
		case t.color:
			c, _ := colorARGB(t.node.Value)
			fmt.Fprintf(&d, "  static const int %s = 0x%08X;\n", name, c)
		case t.node.Tag == "!!int" || t.node.Tag == "!!float":
			v := t.node.Value
			if !strings.Contains(v, ".") {
				v += ".0"
			}
			fmt.Fprintf(&d, "  static const double %s = %s;\n", name, v)
		default:
			fmt.Fprintf(&d, "  static const String %s = '%s';\n", name, t.node.Value)
		}
	}
	d.WriteString("}\n")
	o.Add("packages/shared_gen/lib/src/tokens.g.dart", []byte(d.String()))
	return nil
}
