package gen

import (
	"encoding/json"
	"fmt"
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"gopkg.in/yaml.v3"
)

// TemplateLocale is the locale every other locale is checked against.
const TemplateLocale = "en"

var placeholderRe = regexp.MustCompile(`\{([a-zA-Z_][a-zA-Z0-9_]*)\}`)

type message struct {
	key, text string
	meta      *yaml.Node // "@key" entry, template locale only
}

func readLocale(path string) ([]message, error) {
	root, err := readOrdered(path)
	if err != nil {
		return nil, err
	}
	var msgs []message
	metas := map[string]*yaml.Node{}
	for i := 0; i+1 < len(root.Content); i += 2 {
		k, v := root.Content[i].Value, root.Content[i+1]
		if strings.HasPrefix(k, "@") {
			metas[strings.TrimPrefix(k, "@")] = v
			continue
		}
		if v.Kind != yaml.ScalarNode {
			return nil, fmt.Errorf("%s: %s must be a string", path, k)
		}
		msgs = append(msgs, message{key: k, text: v.Value})
	}
	for i := range msgs {
		msgs[i].meta = metas[msgs[i].key]
	}
	return msgs, nil
}

func placeholders(s string) []string {
	var out []string
	for _, m := range placeholderRe.FindAllStringSubmatch(s, -1) {
		out = append(out, m[1])
	}
	sort.Strings(out)
	return out
}

// I18n generates the typed Dart message table from i18n/*.json.
func I18n(o *Output, dir string) error {
	files, err := filepath.Glob(filepath.Join(o.Root, dir, "*.json"))
	if err != nil {
		return err
	}
	locales := map[string][]message{}
	var names []string
	for _, f := range files {
		loc := strings.TrimSuffix(filepath.Base(f), ".json")
		m, err := readLocale(f)
		if err != nil {
			return err
		}
		locales[loc] = m
		names = append(names, loc)
	}
	sort.Strings(names)
	tmpl, ok := locales[TemplateLocale]
	if !ok {
		return fmt.Errorf("i18n: %s.json (template) missing", TemplateLocale)
	}
	for _, loc := range names {
		have := map[string]string{}
		for _, m := range locales[loc] {
			have[m.key] = m.text
		}
		for _, m := range tmpl {
			t, ok := have[m.key]
			if !ok {
				return fmt.Errorf("i18n: %s.json misses %q", loc, m.key)
			}
			if strings.Join(placeholders(t), ",") != strings.Join(placeholders(m.text), ",") {
				return fmt.Errorf("i18n: %s.json %q has placeholders %v, template has %v", loc, m.key, placeholders(t), placeholders(m.text))
			}
		}
		if len(have) != len(tmpl) {
			return fmt.Errorf("i18n: %s.json has keys the template does not", loc)
		}
	}

	// Dart message table for pure packages (minigames) that cannot use the app's generated
	// AppLocalizations; same lookup and {placeholder} rule as the web table.
	var d strings.Builder
	d.WriteString(Header("//", dir+"/*.json"))
	d.WriteString("\n/// Locales with an i18n/<locale>.json.\nconst List<String> messageLocales = [")
	for i, loc := range names {
		if i > 0 {
			d.WriteString(", ")
		}
		d.WriteString("'" + loc + "'")
	}
	d.WriteString("];\n\n/// Every message key of i18n/en.json.\nenum MessageKey {\n")
	for _, m := range tmpl {
		fmt.Fprintf(&d, "  %s('%s'),\n", Camel(m.key), m.key)
	}
	d.WriteString("  ;\n\n  const MessageKey(this.key);\n\n  /// The key as written in i18n/*.json.\n  final String key;\n}\n\n")
	d.WriteString("const Map<String, Map<String, String>> _messages = {\n")
	for _, loc := range names {
		fmt.Fprintf(&d, "  '%s': {\n", loc)
		for _, m := range locales[loc] {
			fmt.Fprintf(&d, "    %s: %s,\n", dartStr(m.key), dartStr(m.text))
		}
		d.WriteString("  },\n")
	}
	d.WriteString(`};

final RegExp _placeholder = RegExp(r'\{([a-zA-Z_][a-zA-Z0-9_]*)\}');

/// Formats a message; {name} placeholders are replaced from args. Unknown locales fall back to en.
String tr(String locale, MessageKey key, [Map<String, Object> args = const {}]) {
  final table = _messages[locale] ?? _messages['en']!;
  return table[key.key]!.replaceAllMapped(_placeholder, (m) => '${args[m[1]] ?? m[0]}');
}
`)
	o.Add("packages/shared_gen/lib/src/i18n.g.dart", []byte(d.String()))
	return nil
}

// dartStr quotes s as a Dart string literal (single quotes, $ and \\ escaped).
func dartStr(s string) string {
	r := strings.NewReplacer(`\`, `\\`, `'`, `\'`, `$`, `\$`, "\n", `\n`)
	return "'" + r.Replace(s) + "'"
}

func jsonStr(s string) string {
	var b strings.Builder
	enc := json.NewEncoder(&b)
	enc.SetEscapeHTML(false)
	_ = enc.Encode(s)
	return strings.TrimSuffix(b.String(), "\n")
}
