package art

import (
	"bytes"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"

	"gopkg.in/yaml.v3"
)

// SharedGuide marks a line every guide speaks (hints, tutorialDone, reaction lines): one recording, the voice
// of the guide that leads the game is chosen at run time from the bubble, so it is read in a neutral voice.
const SharedGuide = "shared"

// VoiceLine is one line of the voice order for @L40S (M5-S8): the i18n key (= file name), whose voice reads it
// and the text.
type VoiceLine struct {
	Key, Guide, Text string
}

// VoiceLines lists every guide line of GuideKeys with its guide and the text of i18n/<lang>.json, ordered by
// guide (catalog order, shared last) and key. A key missing in the language is an error.
func VoiceLines(root, lang string) ([]VoiceLine, error) {
	keys, err := GuideKeys(root)
	if err != nil {
		return nil, err
	}
	texts, err := i18nTexts(filepath.Join(root, "i18n", lang+".json"))
	if err != nil {
		return nil, err
	}
	guides, gameGuide, err := catalogGuides(root)
	if err != nil {
		return nil, err
	}
	tutorial, err := tutorialGuides(root, gameGuide)
	if err != nil {
		return nil, err
	}
	order := map[string]int{SharedGuide: len(guides)}
	for i, g := range guides {
		order[g] = i
	}
	out := make([]VoiceLine, 0, len(keys))
	for _, k := range keys {
		t, ok := texts[k]
		if !ok {
			return nil, fmt.Errorf("i18n/%s.json: no text for guide line %s", lang, k)
		}
		out = append(out, VoiceLine{Key: k, Guide: lineGuide(k, guides, gameGuide, tutorial), Text: t})
	}
	sort.SliceStable(out, func(i, j int) bool {
		if order[out[i].Guide] != order[out[j].Guide] {
			return order[out[i].Guide] < order[out[j].Guide]
		}
		return out[i].Key < out[j].Key
	})
	return out, nil
}

// VoiceLinesTSV renders the lines as `key<TAB>guide<TAB>text` with a header row.
func VoiceLinesTSV(lines []VoiceLine) []byte {
	var b bytes.Buffer
	b.WriteString("key\tguide\ttext\n")
	for _, l := range lines {
		fmt.Fprintf(&b, "%s\t%s\t%s\n", l.Key, l.Guide, strings.NewReplacer("\t", " ", "\n", " ").Replace(l.Text))
	}
	return b.Bytes()
}

func lineGuide(key string, guides []string, gameGuide, tutorial map[string]string) string {
	if g, ok := tutorial[key]; ok {
		return g
	}
	for _, g := range guides {
		if strings.HasPrefix(key, "guide_"+g+"_") {
			return g
		}
	}
	if i := strings.Index(key, "_comment_"); i > 0 {
		if g, ok := gameGuide[key[:i]]; ok {
			return g
		}
	}
	return SharedGuide
}

// catalogGuides reads content/games/catalog.yaml: the guides in order and the guide of each game (by its engine).
func catalogGuides(root string) ([]string, map[string]string, error) {
	raw, err := os.ReadFile(filepath.Join(root, "content", "games", "catalog.yaml"))
	if err != nil {
		return nil, nil, err
	}
	var c struct {
		Guides  []string `yaml:"guides"`
		Engines []struct {
			ID    string `yaml:"id"`
			Guide string `yaml:"guide"`
		} `yaml:"engines"`
		Games []struct {
			ID     string `yaml:"id"`
			Engine string `yaml:"engine"`
		} `yaml:"games"`
	}
	if err := yaml.Unmarshal(raw, &c); err != nil {
		return nil, nil, fmt.Errorf("catalog.yaml: %w", err)
	}
	engine := map[string]string{}
	for _, e := range c.Engines {
		engine[e.ID] = e.Guide
	}
	games := map[string]string{}
	for _, g := range c.Games {
		games[g.ID] = engine[g.Engine]
	}
	return c.Guides, games, nil
}

// tutorialGuides maps each tutorial `say` key to the tutorial's guide (its `guide:` or the game's guide).
func tutorialGuides(root string, gameGuide map[string]string) (map[string]string, error) {
	files, err := filepath.Glob(filepath.Join(root, "content", "games", "*", "tutorial.yaml"))
	if err != nil {
		return nil, err
	}
	out := map[string]string{}
	for _, f := range files {
		raw, err := os.ReadFile(f)
		if err != nil {
			return nil, err
		}
		var t struct {
			Guide string `yaml:"guide"`
			Steps []struct {
				Say string `yaml:"say"`
			} `yaml:"steps"`
		}
		if err := yaml.Unmarshal(raw, &t); err != nil {
			return nil, fmt.Errorf("%s: %w", f, err)
		}
		g := t.Guide
		if g == "" {
			g = gameGuide[filepath.Base(filepath.Dir(f))]
		}
		for _, s := range t.Steps {
			if s.Say != "" {
				out[s.Say] = g
			}
		}
	}
	return out, nil
}

func i18nTexts(path string) (map[string]string, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	var m map[string]any
	if err := json.Unmarshal(raw, &m); err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	out := map[string]string{}
	for k, v := range m {
		if s, ok := v.(string); ok {
			out[k] = s
		}
	}
	return out, nil
}
