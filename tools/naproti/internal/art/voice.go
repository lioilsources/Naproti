package art

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"

	"gopkg.in/yaml.v3"
)

// sound checks one Ogg file: codec, and length within [minS, maxS] (maxS 0 = no limit). Returns the length.
func (q *qa) sound(path string, minS, maxS float64) float64 {
	info, err := ReadOgg(path)
	if err != nil {
		q.errf("audio", path, "%v", err)
		return 0
	}
	if !contains(q.cfg.Audio.Codecs, info.Codec) {
		q.errf("audio", path, "codec %s, allowed %s", info.Codec, strings.Join(q.cfg.Audio.Codecs, ", "))
	}
	if info.Seconds < minS || (maxS > 0 && info.Seconds > maxS) {
		q.errf("audio", path, "%.2f s, allowed %.2f–%.2f s", info.Seconds, minS, maxS)
	}
	return info.Seconds
}

// babble checks babble/<voice>/01.ogg …: known voices, all syllables numbered without gaps, short (7.4).
func (q *qa) babble() {
	a := q.cfg.Audio
	for _, v := range sortedKeys(q.d.Babble) {
		dir := filepath.Join(q.d.Root, "babble", v)
		if !contains(a.Voices, v) {
			q.errf("babble", dir, "voice %q is not one of %s", v, strings.Join(a.Voices, ", "))
			continue
		}
		files := q.d.Babble[v]
		if len(files) != a.Syllables {
			q.errf("babble", dir, "%d syllables, want %d", len(files), a.Syllables)
		}
		for i, f := range files {
			if want := fmt.Sprintf("%02d.ogg", i+1); filepath.Base(f) != want {
				q.errf("babble", dir, "expected %s, found %s", want, filepath.Base(f))
				break
			}
		}
		for _, f := range files {
			q.sound(f, a.SyllableS[0], a.SyllableS[1])
		}
	}
}

// VoiceDelivery is delivery/voice/<lang>/: one Ogg per guide line, named by its i18n key (NAPROTI_PLAN 8.5).
type VoiceDelivery struct {
	Root    string
	Lang    string
	Lines   map[string]string // key → absolute path
	Unknown []string
}

// ScanVoice reads delivery/voice/<lang>/.
func ScanVoice(root, lang string) (*VoiceDelivery, error) {
	d := &VoiceDelivery{Root: root, Lang: lang, Lines: map[string]string{}}
	entries, err := os.ReadDir(root)
	if err != nil {
		return nil, err
	}
	for _, e := range entries {
		name := e.Name()
		if strings.HasPrefix(name, ".") || name == "SOURCES.yaml" {
			continue
		}
		if !e.IsDir() && strings.HasSuffix(name, ".ogg") {
			d.Lines[strings.TrimSuffix(name, ".ogg")] = filepath.Join(root, name)
			continue
		}
		d.Unknown = append(d.Unknown, name)
	}
	return d, nil
}

// GuideKeys lists the i18n keys the guide speaks (specs/art-delivery.md, Hlas): tutorial `say` keys, comment lines of
// content/reactions.yaml (`guide_<line>`), the hint reasons (`hint<Reason>`) and `tutorialDone`.
func GuideKeys(root string) ([]string, error) {
	set := map[string]bool{"tutorialDone": true}
	for _, r := range []string{"capture", "block", "threat", "safe", "develop", "score", "risk", "generic"} {
		set["hint"+strings.ToUpper(r[:1])+r[1:]] = true
	}
	files, err := filepath.Glob(filepath.Join(root, "content", "games", "*", "tutorial.yaml"))
	if err != nil {
		return nil, err
	}
	for _, f := range files {
		raw, err := os.ReadFile(f)
		if err != nil {
			return nil, err
		}
		var t struct {
			Steps []struct {
				Say string `yaml:"say"`
			} `yaml:"steps"`
		}
		if err := yaml.Unmarshal(raw, &t); err != nil {
			return nil, fmt.Errorf("%s: %w", f, err)
		}
		for _, s := range t.Steps {
			set[s.Say] = true
		}
	}
	raw, err := os.ReadFile(filepath.Join(root, "content", "reactions.yaml"))
	if err != nil {
		return nil, err
	}
	var rows map[string]map[string]yaml.Node
	if err := yaml.Unmarshal(raw, &rows); err != nil {
		return nil, fmt.Errorf("reactions.yaml: %w", err)
	}
	for _, row := range rows {
		n, ok := row["guide"]
		if !ok {
			continue
		}
		var g struct {
			Line string `yaml:"line"`
		}
		if err := n.Decode(&g); err != nil {
			return nil, fmt.Errorf("reactions.yaml: %w", err)
		}
		if g.Line != "" {
			set["guide_"+g.Line] = true
		}
	}
	if err := commentKeys(root, set); err != nil {
		return nil, err
	}
	out := make([]string, 0, len(set))
	for k := range set {
		out = append(out, k)
	}
	sort.Strings(out)
	return out, nil
}

// I18nKeys reads the keys of i18n/<lang>.json.
func I18nKeys(path string) (map[string]bool, error) {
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

// QAVoice checks a voice delivery: every file is an i18n key, an Ogg of allowed length with a commercial licence;
// guide keys without a line are warnings (the guide then shows the bubble and babbles, 8.5).
func QAVoice(cfg *Config, d *VoiceDelivery, keys map[string]bool, guide []string) *Report {
	q := &qa{cfg: cfg, d: &Delivery{Root: d.Root, World: "voice-" + d.Lang},
		r: &Report{World: "voice-" + d.Lang, Tiers: map[string]string{}, Portraits: map[string]string{}}}
	src, err := LoadSources(filepath.Join(d.Root, "SOURCES.yaml"))
	if err != nil {
		q.errf("tree", "SOURCES.yaml", "%v", err)
		src = &Sources{}
	}
	q.src = src
	for _, u := range d.Unknown {
		q.errf("tree", u, "only <key>.ogg belongs in a voice delivery")
	}
	for _, k := range sortedKeys(d.Lines) {
		p := d.Lines[k]
		if !keys[k] {
			q.errf("voice", p, "%s is not a key of i18n/%s.json", k, d.Lang)
		}
		q.sound(p, 0, cfg.Audio.LineMaxS)
		q.license(q.d.Rel(p))
	}
	var missing []string
	for _, k := range guide {
		if _, ok := d.Lines[k]; !ok {
			missing = append(missing, k)
		}
	}
	if len(missing) > 0 {
		q.warnf("voice", ".", "%d of %d guide lines missing (bubble and babble instead): %s", len(missing), len(guide),
			strings.Join(missing, ", "))
	}
	q.finish()
	return q.r
}

// license checks the SOURCES.yaml entry of one delivery file (check 1).
func (q *qa) license(rel string) {
	e, ok := q.src.Lookup(rel)
	if !ok {
		q.errf("license", rel, "no entry in SOURCES.yaml")
		return
	}
	lic, ok := q.src.Licenses[e.License]
	switch {
	case e.License == "":
		q.errf("license", rel, "SOURCES.yaml entry has no licence")
	case !ok:
		q.errf("license", rel, "licence %q is not listed under licenses", e.License)
	case !lic.Commercial:
		q.errf("license", rel, "licence %q does not allow commercial use", e.License)
	}
}

// voiceJSON is voice.json of specs/pack.md.
type voiceJSON struct {
	Lang    string            `json:"lang"`
	Version int               `json:"version"`
	Lines   map[string]string `json:"lines"`
}

// PackVoice writes pack-voice-<lang>-<ver>/ and its zip from a delivery that passed QA.
func PackVoice(cfg *Config, d *VoiceDelivery, rep *Report, version int, out string) (PackResult, error) {
	if !rep.OK {
		return PackResult{}, fmt.Errorf("QA found %d errors; fix the delivery first", rep.Errors)
	}
	if version < 1 {
		return PackResult{}, fmt.Errorf("--version must be at least 1")
	}
	name := fmt.Sprintf("pack-voice-%s-%d", d.Lang, version)
	dir := filepath.Join(out, name)
	if err := os.RemoveAll(dir); err != nil {
		return PackResult{}, err
	}
	v := voiceJSON{Lang: d.Lang, Version: version, Lines: map[string]string{}}
	for _, k := range sortedKeys(d.Lines) {
		rel := "lines/" + k + ".ogg"
		if err := copyFile(d.Lines[k], filepath.Join(dir, rel)); err != nil {
			return PackResult{}, err
		}
		v.Lines[k] = rel
	}
	if err := writeJSON(filepath.Join(dir, "voice.json"), v); err != nil {
		return PackResult{}, err
	}
	res, err := zipDir(dir, dir+".zip")
	if err != nil {
		return PackResult{}, err
	}
	res.Name = name
	res.BudgetMB = cfg.Audio.VoiceMaxMB
	if res.MB > res.BudgetMB {
		res.Warning = fmt.Sprintf("%.1f MB is over the target of %.0f MB (8.5)", res.MB, res.BudgetMB)
	}
	return res, nil
}

// commentKeys adds the guide comment lines (specs/guides.md): the pools of content/guides.yaml
// (`guide_<guide>_<label>_<n>`) and each game's content/games/<id>/comments.yaml (`<id>_comment_<label>_<n>`).
// A repo without guides.yaml adds nothing.
func commentKeys(root string, set map[string]bool) error {
	add := func(prefix string, counts map[string]int) {
		for label, n := range counts {
			for i := 1; i <= n; i++ {
				set[fmt.Sprintf("%s_%s_%d", prefix, strings.ReplaceAll(label, ".", "_"), i)] = true
			}
		}
	}
	raw, err := os.ReadFile(filepath.Join(root, "content", "guides.yaml"))
	if os.IsNotExist(err) {
		return nil
	}
	if err != nil {
		return err
	}
	var g struct {
		Pools map[string]map[string]int `yaml:"pools"`
	}
	if err := yaml.Unmarshal(raw, &g); err != nil {
		return fmt.Errorf("guides.yaml: %w", err)
	}
	for guide, counts := range g.Pools {
		add("guide_"+guide, counts)
	}
	files, err := filepath.Glob(filepath.Join(root, "content", "games", "*", "comments.yaml"))
	if err != nil {
		return err
	}
	for _, f := range files {
		raw, err := os.ReadFile(f)
		if err != nil {
			return err
		}
		var counts map[string]int
		if err := yaml.Unmarshal(raw, &counts); err != nil {
			return fmt.Errorf("%s: %w", f, err)
		}
		add(filepath.Base(filepath.Dir(f))+"_comment", counts)
	}
	return nil
}
