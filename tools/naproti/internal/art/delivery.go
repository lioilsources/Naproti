package art

import (
	"bytes"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"

	"gopkg.in/yaml.v3"
)

// Member is one character of a world (Naproti-content/content/worlds/<world>/cast.yaml).
type Member struct {
	ID    string `yaml:"id" json:"id"`
	Team  string `yaml:"team" json:"team"` // a, b or "" for neutral characters
	Role  string `yaml:"role" json:"role"`
	Voice string `yaml:"voice" json:"voice"`
}

// Cast is the cast.yaml of one world.
type Cast struct {
	World     string            `yaml:"world"`
	Teams     map[string]Team   `yaml:"teams"`
	Materials map[string]string `yaml:"materials"`
	Cast      []Member          `yaml:"cast"`
}

// Team carries the team colour used behind portraits.
type Team struct {
	Color string `yaml:"color" json:"color"`
}

var (
	roles        = map[string]bool{"pawn": true, "runner": true, "heavy": true, "sage": true, "queen": true, "king": true, "critter": true, "racer": true, "guide": true}
	voices       = map[string]bool{"maly": true, "velky": true, "pisklavy": true, "brucoun": true, "robot": true, "bublavy": true}
	idPattern    = regexp.MustCompile(`^[a-z][a-z0-9_]*$`)
	framePattern = regexp.MustCompile(`^(\d{4})\.png$`)
	// syllablePattern names one babble syllable: 01.ogg … 99.ogg.
	syllablePattern = regexp.MustCompile(`^\d{2}\.ogg$`)
	colorPattern = regexp.MustCompile(`^#[0-9A-Fa-f]{6}$`)
)

// FigureClips returns the clips a figure class must have (art-delivery.md, Klipy).
func FigureClips(class string) []string {
	if class == "A" {
		return []string{"idle", "hop", "cheer", "sad", "wave", "talk", "hit", "sleep"}
	}
	return []string{"idle", "hop", "cheer", "sad"}
}

// PortraitClips returns the clips a portrait class must have.
func PortraitClips(class string) []string {
	if class == "P1" {
		return []string{"blink", "wave", "dance", "sad"}
	}
	return []string{"blink", "wave"}
}

// FigureClass maps a role to its figure class.
func FigureClass(role string) string {
	switch role {
	case "king", "queen", "guide":
		return "A"
	}
	return "B"
}

// PortraitClass maps a role to its portrait class.
func PortraitClass(role string) string {
	switch role {
	case "runner", "queen", "king", "guide":
		return "P1"
	}
	return "P2"
}

// LoadCast reads and checks cast.yaml.
func LoadCast(path string) (*Cast, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	// Not strict: the art session keeps its own fields (description, palette, prompts) in the same file.
	var c Cast
	if err := yaml.Unmarshal(raw, &c); err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	var errs []string
	seen := map[string]bool{}
	for t, team := range c.Teams {
		if t != "a" && t != "b" {
			errs = append(errs, fmt.Sprintf("team %q: only a and b", t))
		}
		if !colorPattern.MatchString(team.Color) {
			errs = append(errs, fmt.Sprintf("team %s: colour %q is not #RRGGBB", t, team.Color))
		}
	}
	for _, m := range c.Cast {
		switch {
		case !idPattern.MatchString(m.ID):
			errs = append(errs, fmt.Sprintf("cast id %q: lower-case letters, digits and _", m.ID))
		case seen[m.ID]:
			errs = append(errs, fmt.Sprintf("cast id %q twice", m.ID))
		}
		seen[m.ID] = true
		if !roles[m.Role] {
			errs = append(errs, fmt.Sprintf("%s: unknown role %q", m.ID, m.Role))
		}
		if m.Team != "" && m.Team != "a" && m.Team != "b" {
			errs = append(errs, fmt.Sprintf("%s: team must be a, b or empty", m.ID))
		}
		if m.Voice != "" && !voices[m.Voice] {
			errs = append(errs, fmt.Sprintf("%s: unknown voice %q", m.ID, m.Voice))
		}
	}
	if len(errs) > 0 {
		return nil, fmt.Errorf("%s:\n  %s", path, strings.Join(errs, "\n  "))
	}
	return &c, nil
}

// License is one licence named in SOURCES.yaml.
type License struct {
	Commercial bool   `yaml:"commercial"`
	URL        string `yaml:"url"`
	Note       string `yaml:"note"`
}

// Source is the origin of one file, or of every file under a directory when the key ends with "/".
type Source struct {
	Model    string `yaml:"model"`
	Workflow string `yaml:"workflow"`
	Seed     int64  `yaml:"seed"`
	License  string `yaml:"license"`
	Fps      int    `yaml:"fps"`
}

// Sources is SOURCES.yaml.
type Sources struct {
	Licenses map[string]License `yaml:"licenses"`
	Files    map[string]Source  `yaml:"files"`
}

// LoadSources reads SOURCES.yaml.
func LoadSources(path string) (*Sources, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	var s Sources
	dec := yaml.NewDecoder(bytes.NewReader(raw))
	dec.KnownFields(true)
	if err := dec.Decode(&s); err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	return &s, nil
}

// Lookup returns the entry for rel: the exact file, else the longest directory prefix.
func (s *Sources) Lookup(rel string) (Source, bool) {
	if e, ok := s.Files[rel]; ok {
		return e, true
	}
	if e, ok := s.Files["./"]; ok && !strings.Contains(rel, "/") {
		return e, true // "./" covers the files at the delivery root (voice lines)
	}
	best, found := "", false
	for k := range s.Files {
		if strings.HasSuffix(k, "/") && strings.HasPrefix(rel, k) && len(k) > len(best) {
			best, found = k, true
		}
	}
	if !found {
		return Source{}, false
	}
	return s.Files[best], true
}

// Clip is one numbered frame sequence.
type Clip struct {
	Name   string
	Dir    string   // absolute
	Frames []string // absolute paths, 0001.png …
}

// Item is one figure or portrait of a cast member.
type Item struct {
	ID    string
	Still string // absolute path, "" if missing
	Clips map[string]*Clip
}

// Delivery is the scanned tree delivery/<world>/.
type Delivery struct {
	Root      string
	World     string
	Figures   map[string]*Item
	Portraits map[string]*Item
	Props     []string            // absolute paths
	Board     []string            // absolute paths
	Puzzle    []string            // absolute paths
	Dice      map[string]*Item    // type → roll and face_<n> clips
	Audio     []string            // absolute paths
	Babble    map[string][]string // voice → syllables 01.ogg … (guides delivery, NAPROTI_PLAN 7.4)
	Unknown   []string            // relative paths that fit no slot
	Gaps      map[string][]string // clip dir → problems with frame numbering
}

// Scan walks delivery/<world>/ and sorts every file into its slot. It never fails on content;
// content problems are found by QA.
func Scan(root, world string) (*Delivery, error) {
	d := &Delivery{Root: root, World: world, Figures: map[string]*Item{}, Portraits: map[string]*Item{},
		Dice: map[string]*Item{}, Gaps: map[string][]string{}, Babble: map[string][]string{}}
	if _, err := os.Stat(root); err != nil {
		return nil, err
	}
	err := filepath.WalkDir(root, func(path string, e os.DirEntry, err error) error {
		if err != nil || e.IsDir() {
			return err
		}
		rel, _ := filepath.Rel(root, path)
		rel = filepath.ToSlash(rel)
		parts := strings.Split(rel, "/")
		if strings.HasPrefix(parts[len(parts)-1], ".") || rel == "SOURCES.yaml" {
			return nil
		}
		ok := false
		switch parts[0] {
		case "figures", "portraits", "dice":
			ok = d.addItem(parts, path)
		case "props":
			ok = len(parts) == 2 && strings.HasSuffix(rel, ".png")
			if ok {
				d.Props = append(d.Props, path)
			}
		case "board":
			ok = len(parts) == 2 && strings.HasSuffix(rel, ".png")
			if ok {
				d.Board = append(d.Board, path)
			}
		case "puzzle":
			ok = len(parts) == 2 && strings.HasSuffix(rel, ".png")
			if ok {
				d.Puzzle = append(d.Puzzle, path)
			}
		case "babble":
			ok = len(parts) == 3 && idPattern.MatchString(parts[1]) && syllablePattern.MatchString(parts[2])
			if ok {
				d.Babble[parts[1]] = append(d.Babble[parts[1]], path)
			}
		case "audio":
			ok = len(parts) == 2 && strings.HasSuffix(rel, ".ogg")
			if ok {
				d.Audio = append(d.Audio, path)
			}
		}
		if !ok {
			d.Unknown = append(d.Unknown, rel)
		}
		return nil
	})
	if err != nil {
		return nil, err
	}
	for _, files := range d.Babble {
		sort.Strings(files)
	}
	for _, group := range []map[string]*Item{d.Figures, d.Portraits, d.Dice} {
		for _, it := range group {
			for _, c := range it.Clips {
				sort.Strings(c.Frames)
				for i, f := range c.Frames {
					want := fmt.Sprintf("%04d.png", i+1)
					if filepath.Base(f) != want {
						d.Gaps[c.Dir] = append(d.Gaps[c.Dir], fmt.Sprintf("expected %s, found %s", want, filepath.Base(f)))
						break
					}
				}
			}
		}
	}
	return d, nil
}

// addItem files figures/<id>/still.png, figures/<id>/<clip>/0001.png and the same for portraits and dice.
func (d *Delivery) addItem(parts []string, path string) bool {
	group := map[string]map[string]*Item{"figures": d.Figures, "portraits": d.Portraits, "dice": d.Dice}[parts[0]]
	if len(parts) < 3 || !idPattern.MatchString(parts[1]) {
		return false
	}
	it := group[parts[1]]
	if it == nil {
		it = &Item{ID: parts[1], Clips: map[string]*Clip{}}
		group[parts[1]] = it
	}
	if len(parts) == 3 && parts[2] == "still.png" && parts[0] != "dice" {
		it.Still = path
		return true
	}
	if len(parts) == 4 && framePattern.MatchString(parts[3]) && idPattern.MatchString(parts[2]) {
		c := it.Clips[parts[2]]
		if c == nil {
			c = &Clip{Name: parts[2], Dir: filepath.Dir(path)}
			it.Clips[parts[2]] = c
		}
		c.Frames = append(c.Frames, path)
		return true
	}
	return false
}

// Rel returns path relative to the delivery root with forward slashes.
func (d *Delivery) Rel(path string) string {
	rel, err := filepath.Rel(d.Root, path)
	if err != nil {
		return path
	}
	return filepath.ToSlash(rel)
}

func sortedKeys[V any](m map[string]V) []string {
	keys := make([]string, 0, len(m))
	for k := range m {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	return keys
}
