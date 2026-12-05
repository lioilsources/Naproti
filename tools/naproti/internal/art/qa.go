package art

import (
	"encoding/json"
	"fmt"
	"image"
	"math"
	"os"
	"path/filepath"
	"sort"
	"strings"
)

// Finding is one QA result line.
type Finding struct {
	Path  string `json:"path"`
	Check string `json:"check"`
	Level string `json:"level"` // error | warning
	Msg   string `json:"msg"`
}

// Report is qa/<world>/report.json.
type Report struct {
	World     string            `json:"world"`
	OK        bool              `json:"ok"`
	Errors    int               `json:"errors"`
	Warnings  int               `json:"warnings"`
	Tiers     map[string]string `json:"tiers"`     // figure id → L0 | L1 | L2
	Portraits map[string]string `json:"portraits"` // portrait id → L0 | L1 | L2
	Findings  []Finding         `json:"findings"`
}

type qa struct {
	cfg *Config
	d   *Delivery
	src *Sources
	r   *Report
}

func (q *qa) add(level, check, path, format string, args ...any) {
	rel := path
	if filepath.IsAbs(path) {
		rel = q.d.Rel(path)
	}
	q.r.Findings = append(q.r.Findings, Finding{Path: rel, Check: check, Level: level, Msg: fmt.Sprintf(format, args...)})
}

func (q *qa) errf(check, path, format string, args ...any) {
	q.add("error", check, path, format, args...)
}
func (q *qa) warnf(check, path, format string, args ...any) {
	q.add("warning", check, path, format, args...)
}

// QA checks a scanned delivery against the cast and thresholds (art-delivery.md, Kontrola).
func QA(cfg *Config, d *Delivery, cast *Cast) *Report {
	q := &qa{cfg: cfg, d: d, r: &Report{World: d.World, Tiers: map[string]string{}, Portraits: map[string]string{}}}
	src, err := LoadSources(filepath.Join(d.Root, "SOURCES.yaml"))
	if err != nil {
		q.errf("tree", "SOURCES.yaml", "%v", err)
		src = &Sources{}
	}
	q.src = src
	q.tree(cast)
	members := map[string]Member{}
	for _, m := range cast.Cast {
		members[m.ID] = m
	}
	for _, id := range sortedKeys(d.Figures) {
		if m, ok := members[id]; ok {
			q.r.Tiers[id] = q.figure(d.Figures[id], FigureClass(m.Role))
		}
	}
	for _, id := range sortedKeys(d.Portraits) {
		if m, ok := members[id]; ok {
			q.r.Portraits[id] = q.portrait(d.Portraits[id], PortraitClass(m.Role))
		}
	}
	for _, m := range cast.Cast {
		if _, ok := q.r.Tiers[m.ID]; !ok {
			q.r.Tiers[m.ID] = "L0"
		}
		if _, ok := q.r.Portraits[m.ID]; !ok {
			q.r.Portraits[m.ID] = "L0"
		}
	}
	for _, p := range d.Props {
		q.flat(p, "props", 512, false)
	}
	for _, p := range d.Board {
		q.flat(p, "board", 512, true)
	}
	for _, p := range d.Puzzle {
		q.flat(p, "puzzle", 1024, true)
	}
	for _, t := range sortedKeys(d.Dice) {
		q.die(d.Dice[t])
	}
	for _, p := range d.Audio {
		limit := cfg.Audio.SoundMaxS
		if strings.TrimSuffix(filepath.Base(p), ".ogg") == "music" {
			limit = cfg.Audio.MusicMaxS
		}
		q.sound(p, 0, limit)
	}
	q.babble()
	q.finish()
	return q.r
}

// finish sorts the findings and counts them.
func (q *qa) finish() {
	sort.SliceStable(q.r.Findings, func(i, j int) bool { return q.r.Findings[i].Path < q.r.Findings[j].Path })
	for _, f := range q.r.Findings {
		if f.Level == "error" {
			q.r.Errors++
		} else {
			q.r.Warnings++
		}
	}
	q.r.OK = q.r.Errors == 0
}

// tree: names, unknown files, cast coverage, SOURCES.yaml coverage and licences (check 1).
func (q *qa) tree(cast *Cast) {
	if cast.World != q.d.World {
		q.errf("tree", "cast.yaml", "world is %q, delivery is %q", cast.World, q.d.World)
	}
	for _, u := range q.d.Unknown {
		q.errf("tree", u, "file fits no slot of specs/art-delivery.md")
	}
	for dir, gaps := range q.d.Gaps {
		q.errf("tree", dir, "frames must be numbered 0001… without gaps: %s", strings.Join(gaps, "; "))
	}
	members := map[string]bool{}
	for _, m := range cast.Cast {
		members[m.ID] = true
		if it := q.d.Figures[m.ID]; it == nil || it.Still == "" {
			q.warnf("tree", "figures/"+m.ID, "no still.png yet: the app draws L0")
		}
		if it := q.d.Portraits[m.ID]; it == nil || it.Still == "" {
			q.warnf("tree", "portraits/"+m.ID, "no still.png yet: the app draws L0")
		}
	}
	for _, group := range []struct {
		name  string
		items map[string]*Item
	}{{"figures", q.d.Figures}, {"portraits", q.d.Portraits}} {
		for id, it := range group.items {
			if !members[id] {
				q.errf("tree", group.name+"/"+id, "%s is not in cast.yaml", id)
			}
			if it.Still == "" && len(it.Clips) > 0 {
				q.errf("tree", group.name+"/"+id, "clips without still.png: nothing moves without an approved image")
			}
		}
	}
	for _, rel := range q.allFiles() {
		q.license(rel)
	}
}

func (q *qa) allFiles() []string {
	var out []string
	add := func(p string) { out = append(out, q.d.Rel(p)) }
	for _, g := range []map[string]*Item{q.d.Figures, q.d.Portraits, q.d.Dice} {
		for _, it := range g {
			if it.Still != "" {
				add(it.Still)
			}
			for _, c := range it.Clips {
				for _, f := range c.Frames {
					add(f)
				}
			}
		}
	}
	for _, files := range q.d.Babble {
		for _, p := range files {
			add(p)
		}
	}
	for _, list := range [][]string{q.d.Props, q.d.Board, q.d.Puzzle, q.d.Audio} {
		for _, p := range list {
			add(p)
		}
	}
	sort.Strings(out)
	return out
}

// figure checks one figure and returns the tier the pack will use.
func (q *qa) figure(it *Item, class string) string {
	if it.Still == "" {
		return "L0"
	}
	still, err := loadPNG(it.Still)
	if err != nil {
		q.errf("size", it.Still, "%v", err)
		return "L0"
	}
	tier := "L1"
	if still.Rect.Dx() != 1024 || still.Rect.Dy() != 1024 {
		q.errf("size", it.Still, "is %dx%d, must be 1024x1024", still.Rect.Dx(), still.Rect.Dy())
		tier = "L0"
	}
	q.alpha(it.Still, still)
	if len(it.Clips) == 0 {
		return tier
	}
	want := FigureClips(class)
	if q.clipSet(it, want) && tier == "L1" {
		tier = "L2"
	}
	for _, name := range sortedKeys(it.Clips) {
		c := it.Clips[name]
		if !contains(want, name) {
			continue
		}
		frames, ok := q.frames(c, q.cfg.ClipSeconds[name])
		if !ok {
			tier = "L1"
			continue
		}
		bad := false
		for i, f := range frames {
			if f.Rect.Dx() != still.Rect.Dx() || f.Rect.Dy() != still.Rect.Dy() {
				q.errf("size", c.Frames[i], "frame is %dx%d, still is %dx%d", f.Rect.Dx(), f.Rect.Dy(), still.Rect.Dx(), still.Rect.Dy())
				bad = true
				break
			}
			if b := opaqueBounds(f, q.cfg.AlphaCutoff); b.Dy() < 512 {
				q.errf("size", c.Frames[i], "figure is %d px tall, must be at least 512", b.Dy())
				bad = true
				break
			}
			if !q.alpha(c.Frames[i], f) {
				bad = true
				break
			}
		}
		if bad {
			tier = "L1"
			continue
		}
		if name == "idle" {
			q.footDrift(c, frames)
		}
		if !q.seam(c, frames) {
			tier = "L1"
		}
	}
	return tier
}

// alpha checks that a figure image is cut out (has transparency) and has no stray islands (check 3).
func (q *qa) alpha(path string, n *image.NRGBA) bool {
	if isOpaque(n) {
		q.errf("alpha", path, "figure has no transparency: background was not cut out")
		return false
	}
	if s := strayPixels(n, q.cfg.AlphaCutoff); s > q.cfg.IslandMaxPx {
		q.errf("alpha", path, "alpha island of %d px outside the figure (max %d)", s, q.cfg.IslandMaxPx)
		return false
	}
	return true
}

// clipSet reports whether every required clip is present; missing clips are a warning (the pack uses L1).
func (q *qa) clipSet(it *Item, want []string) bool {
	all := true
	for _, w := range want {
		if _, ok := it.Clips[w]; !ok {
			all = false
		}
	}
	var extra []string
	for name := range it.Clips {
		if !contains(want, name) {
			extra = append(extra, name)
		}
	}
	sort.Strings(extra)
	for _, e := range extra {
		q.errf("tree", it.Clips[e].Dir, "clip %q is not in this class", e)
	}
	if !all {
		var missing []string
		for _, w := range want {
			if _, ok := it.Clips[w]; !ok {
				missing = append(missing, w)
			}
		}
		dir := filepath.Dir(it.Still)
		q.warnf("tree", dir, "clips missing (%s): the pack uses L1 until they come", strings.Join(missing, ", "))
	}
	return all && len(extra) == 0
}

// frames loads a clip and checks its fps and length (check 2).
func (q *qa) frames(c *Clip, seconds float64) ([]*image.NRGBA, bool) {
	rel := q.d.Rel(c.Dir) + "/"
	e, _ := q.src.Lookup(rel + "0001.png")
	if e.Fps < q.cfg.FpsMin {
		q.errf("fps", c.Dir, "fps is %d in SOURCES.yaml, must be at least %d", e.Fps, q.cfg.FpsMin)
		return nil, false
	}
	if seconds > 0 {
		got := float64(len(c.Frames)) / float64(e.Fps)
		if math.Abs(got-seconds) > seconds*q.cfg.ClipTolerance {
			q.errf("fps", c.Dir, "clip lasts %.2f s (%d frames at %d fps), expected %.2f s", got, len(c.Frames), e.Fps, seconds)
			return nil, false
		}
	}
	out := make([]*image.NRGBA, len(c.Frames))
	for i, f := range c.Frames {
		img, err := loadPNG(f)
		if err != nil {
			q.errf("size", f, "%v", err)
			return nil, false
		}
		out[i] = img
	}
	return out, true
}

// footDrift: in idle the foot may not move by more than foot_drift_max of the figure height (check 3).
func (q *qa) footDrift(c *Clip, frames []*image.NRGBA) {
	x0, y0, h0, ok := foot(frames[0], q.cfg.AlphaCutoff)
	if !ok {
		return
	}
	worst, at := 0.0, 0
	for i, f := range frames {
		x, y, _, ok := foot(f, q.cfg.AlphaCutoff)
		if !ok {
			continue
		}
		if d := math.Hypot(x-x0, y-y0) / float64(h0); d > worst {
			worst, at = d, i
		}
	}
	if worst > q.cfg.FootDriftMax {
		q.errf("foot", c.Frames[at], "foot moved by %.1f %% of the height (max %.1f %%)", worst*100, q.cfg.FootDriftMax*100)
	}
}

// seam: the clip starts and ends in the default pose; for loops this is also the loop seam (check 5).
func (q *qa) seam(c *Clip, frames []*image.NRGBA) bool {
	d := meanDiff(frames[0], frames[len(frames)-1], q.cfg.AlphaCutoff)
	if d > q.cfg.SeamMax {
		kind := "first and last frame differ"
		if q.cfg.isLoop(c.Name) {
			kind = "loop seam"
		}
		q.errf("seam", c.Dir, "%s: %.3f (max %.3f)", kind, d, q.cfg.SeamMax)
		return false
	}
	return true
}

// portrait checks one living picture and returns its tier.
func (q *qa) portrait(it *Item, class string) string {
	if it.Still == "" {
		return "L0"
	}
	still, err := loadPNG(it.Still)
	if err != nil {
		q.errf("size", it.Still, "%v", err)
		return "L0"
	}
	if still.Rect.Dx() != 800 || still.Rect.Dy() != 1100 {
		q.errf("size", it.Still, "is %dx%d, must be 800x1100", still.Rect.Dx(), still.Rect.Dy())
		return "L0"
	}
	if !isOpaque(still) {
		q.errf("alpha", it.Still, "portrait must not have transparency")
		return "L0"
	}
	if len(it.Clips) == 0 {
		return "L1"
	}
	tier := "L1"
	want := PortraitClips(class)
	if q.clipSet(it, want) {
		tier = "L2"
	}
	strip := max(1, int(float64(min(800, 1100))*q.cfg.EdgeStrip))
	for _, name := range sortedKeys(it.Clips) {
		c := it.Clips[name]
		if !contains(want, name) {
			continue
		}
		frames, ok := q.frames(c, q.cfg.PortraitClipSeconds[name])
		if !ok {
			tier = "L1"
			continue
		}
		bad := false
		for i, f := range frames {
			if f.Rect.Dx() != 800 || f.Rect.Dy() != 1100 {
				q.errf("size", c.Frames[i], "frame is %dx%d, must be 800x1100", f.Rect.Dx(), f.Rect.Dy())
				bad = true
				break
			}
			if !isOpaque(f) {
				q.errf("alpha", c.Frames[i], "portrait frame must not have transparency")
				bad = true
				break
			}
			if d := edgeDiff(frames[0], f, strip); d > q.cfg.EdgeBgMax {
				q.errf("edge", c.Frames[i], "background at the edges moved: %.3f (max %.3f)", d, q.cfg.EdgeBgMax)
				bad = true
				break
			}
		}
		if bad || !q.seam(c, frames) {
			tier = "L1"
		}
	}
	return tier
}

// flat checks a prop (RGBA with transparency) or a board material (opaque).
func (q *qa) flat(path, kind string, size int, opaque bool) {
	img, err := loadPNG(path)
	if err != nil {
		q.errf("size", path, "%v", err)
		return
	}
	if img.Rect.Dx() != size || img.Rect.Dy() != size {
		q.errf("size", path, "is %dx%d, must be %dx%d", img.Rect.Dx(), img.Rect.Dy(), size, size)
	}
	if opaque && !isOpaque(img) {
		q.errf("alpha", path, "%s material must not have transparency", kind)
	}
	if !opaque && isOpaque(img) {
		q.errf("alpha", path, "%s needs a transparent background", kind)
	}
}

var diceFaces = map[string]int{"d4": 4, "d6": 6, "d8": 8, "d10": 10, "d12": 12, "d20": 20, "color": 6}

// die checks dice/<type>/roll and face_<n> sequences.
func (q *qa) die(it *Item) {
	faces, ok := diceFaces[it.ID]
	if !ok {
		q.errf("tree", "dice/"+it.ID, "unknown die type %q", it.ID)
		return
	}
	dir := "dice/" + it.ID
	for _, name := range sortedKeys(it.Clips) {
		c := it.Clips[name]
		switch {
		case name == "roll":
			if len(c.Frames) != 16 {
				q.errf("size", c.Dir, "roll has %d frames, must be 16", len(c.Frames))
			}
		case strings.HasPrefix(name, "face_"):
			var n int
			if _, err := fmt.Sscanf(name, "face_%d", &n); err != nil || n < 1 || n > faces {
				q.errf("tree", c.Dir, "face must be face_1 … face_%d", faces)
				continue
			}
			if len(c.Frames) < 4 || len(c.Frames) > 6 {
				q.errf("size", c.Dir, "face has %d frames, must be 4–6", len(c.Frames))
			}
		default:
			q.errf("tree", c.Dir, "dice clips are roll and face_<n>")
			continue
		}
		for _, f := range c.Frames {
			img, err := loadPNG(f)
			if err != nil {
				q.errf("size", f, "%v", err)
				break
			}
			if img.Rect.Dx() != 256 || img.Rect.Dy() != 256 {
				q.errf("size", f, "is %dx%d, must be 256x256", img.Rect.Dx(), img.Rect.Dy())
				break
			}
		}
	}
	if _, ok := it.Clips["roll"]; !ok {
		q.warnf("tree", dir, "no roll: the app draws dice by code")
	}
	for n := 1; n <= faces; n++ {
		if _, ok := it.Clips[fmt.Sprintf("face_%d", n)]; !ok {
			q.warnf("tree", dir, "face_%d missing: the app draws dice by code", n)
			break
		}
	}
}

// WriteReport stores the report as indented JSON.
func WriteReport(path string, r *Report) error {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	b, err := json.MarshalIndent(r, "", "  ")
	if err != nil {
		return err
	}
	return os.WriteFile(path, append(b, '\n'), 0o644)
}

func contains(list []string, s string) bool {
	for _, l := range list {
		if l == s {
			return true
		}
	}
	return false
}
