package art

import (
	"archive/zip"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"image"
	"io"
	"math"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strings"
	"time"
)

// PackOptions controls one `naproti art pack` run.
type PackOptions struct {
	Version int
	Out     string // directory receiving pack-<world>-<ver>-<d>/ and .zip
	Format  string // webp (default, needs cwebp) or png
	Cwebp   string // cwebp binary, default "cwebp" from PATH
}

// PackResult describes one written pack.
type PackResult struct {
	Name     string  `json:"name"`
	Zip      string  `json:"zip"`
	Sha256   string  `json:"sha256"`
	Bytes    int64   `json:"bytes"`
	MB       float64 `json:"mb"`
	BudgetMB float64 `json:"budget_mb"`
	Warning  string  `json:"warning,omitempty"`
}

type packer struct {
	cfg  *Config
	d    *Delivery
	cast *Cast
	rep  *Report
	opt  PackOptions
	den  Density
	dir  string
	src  *Sources
}

// Pack writes the 1x and 2x packs of a delivery that passed QA.
func Pack(cfg *Config, d *Delivery, cast *Cast, rep *Report, opt PackOptions) ([]PackResult, error) {
	if !rep.OK {
		return nil, fmt.Errorf("QA found %d errors; fix the delivery first", rep.Errors)
	}
	if opt.Version < 1 {
		return nil, fmt.Errorf("--version must be at least 1")
	}
	if opt.Format == "" {
		opt.Format = "webp"
	}
	if opt.Format != "webp" && opt.Format != "png" {
		return nil, fmt.Errorf("format %q: webp or png", opt.Format)
	}
	if opt.Cwebp == "" {
		opt.Cwebp = "cwebp"
	}
	if opt.Format == "webp" {
		if _, err := exec.LookPath(opt.Cwebp); err != nil {
			return nil, fmt.Errorf("cwebp not found (install the webp tools or use --format png): %w", err)
		}
	}
	src, err := LoadSources(filepath.Join(d.Root, "SOURCES.yaml"))
	if err != nil {
		return nil, err
	}
	var out []PackResult
	for _, den := range []string{"1x", "2x"} {
		name := fmt.Sprintf("pack-%s-%d-%s", d.World, opt.Version, den)
		p := &packer{cfg: cfg, d: d, cast: cast, rep: rep, opt: opt, den: cfg.Density[den], dir: filepath.Join(opt.Out, name), src: src}
		if err := os.RemoveAll(p.dir); err != nil {
			return nil, err
		}
		if err := p.write(den); err != nil {
			return nil, fmt.Errorf("%s: %w", name, err)
		}
		res, err := zipDir(p.dir, p.dir+".zip")
		if err != nil {
			return nil, err
		}
		res.Name = name
		res.BudgetMB = cfg.BudgetMB[den]
		switch {
		case res.MB > cfg.BudgetMB["max"]:
			return nil, fmt.Errorf("%s is %.1f MB, over the hard limit of %.0f MB (11.5)", name, res.MB, cfg.BudgetMB["max"])
		case res.MB > res.BudgetMB:
			res.Warning = fmt.Sprintf("%.1f MB is over the target of %.0f MB", res.MB, res.BudgetMB)
		}
		out = append(out, res)
	}
	return out, nil
}

// worldJSON is world.json of specs/pack.md.
type worldJSON struct {
	ID        string            `json:"id"`
	Version   int               `json:"version"`
	Density   string            `json:"density"`
	Teams     map[string]Team   `json:"teams"`
	Cast      []Member          `json:"cast"`
	Tiers     map[string]string `json:"tiers"`
	Portraits map[string]string `json:"portraits"`
	Slots     map[string]string `json:"slots"`
	Materials map[string]string `json:"materials"`
	Babble    map[string]int    `json:"babble,omitempty"`
}

type clipJSON struct {
	Frames []int `json:"frames"`
	Loop   bool  `json:"loop"`
}

type figureJSON struct {
	Tier  string              `json:"tier"`
	Class string              `json:"class"`
	Pivot [2]float64          `json:"pivot"`
	Size  [2]int              `json:"size"`
	Fps   int                 `json:"fps,omitempty"`
	Pages int                 `json:"pages,omitempty"`
	Grid  [2]int              `json:"grid,omitempty"`
	Clips map[string]clipJSON `json:"clips,omitempty"`
}

type portraitJSON struct {
	Tier  string              `json:"tier"`
	Class string              `json:"class"`
	Size  [2]int              `json:"size"`
	Fps   int                 `json:"fps,omitempty"`
	Pages int                 `json:"pages,omitempty"`
	Grid  [2]int              `json:"grid,omitempty"`
	Clips map[string]clipJSON `json:"clips,omitempty"`
}

type diceJSON struct {
	Size  [2]int           `json:"size"`
	Fps   int              `json:"fps"`
	Pages int              `json:"pages"`
	Grid  [2]int           `json:"grid"`
	Roll  []int            `json:"roll"`
	Faces map[string][]int `json:"faces"`
}

func (p *packer) write(den string) error {
	w := worldJSON{ID: p.d.World, Version: p.opt.Version, Density: den, Teams: p.cast.Teams, Cast: p.cast.Cast,
		Tiers: map[string]string{}, Portraits: map[string]string{}, Slots: map[string]string{}, Materials: p.cast.Materials}
	if w.Teams == nil {
		w.Teams = map[string]Team{}
	}
	if w.Materials == nil {
		w.Materials = map[string]string{}
	}
	for _, m := range p.cast.Cast {
		w.Tiers[m.ID], w.Portraits[m.ID] = "L0", "L0"
		if it := p.d.Figures[m.ID]; it != nil && p.rep.Tiers[m.ID] != "L0" {
			tier, err := p.figure(it, m, p.rep.Tiers[m.ID])
			if err != nil {
				return err
			}
			w.Tiers[m.ID] = tier
		}
		if it := p.d.Portraits[m.ID]; it != nil && p.rep.Portraits[m.ID] != "L0" {
			tier, err := p.portrait(it, m, p.rep.Portraits[m.ID])
			if err != nil {
				return err
			}
			w.Portraits[m.ID] = tier
		}
	}
	for _, list := range []struct {
		kind  string
		files []string
		size  int
	}{{"board", p.d.Board, p.den.Board}, {"props", p.d.Props, p.den.Prop}, {"puzzle", p.d.Puzzle, p.den.Puzzle}} {
		for _, f := range list.files {
			img, err := loadPNG(f)
			if err != nil {
				return err
			}
			name := strings.TrimSuffix(filepath.Base(f), ".png")
			rel, err := p.save(list.kind+"/"+name, scaleInto(img, img.Rect, list.size, list.size))
			if err != nil {
				return err
			}
			w.Slots[list.kind+"."+name] = rel
		}
	}
	for _, t := range sortedKeys(p.d.Dice) {
		rel, err := p.die(p.d.Dice[t])
		if err != nil {
			return err
		}
		if rel != "" {
			w.Slots["dice."+t] = rel
		}
	}
	for _, f := range p.d.Audio {
		name := filepath.Base(f)
		if err := copyFile(f, filepath.Join(p.dir, "audio", name)); err != nil {
			return err
		}
		w.Slots["audio."+strings.TrimSuffix(name, ".ogg")] = "audio/" + name
	}
	for _, v := range sortedKeys(p.d.Babble) {
		if w.Babble == nil {
			w.Babble = map[string]int{}
		}
		for _, f := range p.d.Babble[v] {
			if err := copyFile(f, filepath.Join(p.dir, "babble", v, filepath.Base(f))); err != nil {
				return err
			}
		}
		w.Babble[v] = len(p.d.Babble[v])
	}
	return writeJSON(filepath.Join(p.dir, "world.json"), w)
}

// sampled returns the clip frames resampled to pack_fps (nearest earlier frame).
func (p *packer) sampled(c *Clip) []string {
	e, _ := p.src.Lookup(p.d.Rel(c.Dir) + "/0001.png")
	n := max(1, int(math.Round(float64(len(c.Frames))*float64(p.cfg.PackFps)/float64(e.Fps))))
	out := make([]string, n)
	for i := range out {
		out[i] = c.Frames[min(len(c.Frames)-1, i*e.Fps/p.cfg.PackFps)]
	}
	return out
}

func (p *packer) figure(it *Item, m Member, tier string) (string, error) {
	class := FigureClass(m.Role)
	still, err := loadPNG(it.Still)
	if err != nil {
		return "", err
	}
	cut := p.cfg.AlphaCutoff
	box := opaqueBounds(still, cut)
	clips := FigureClips(class)
	var frames [][]string
	if tier == "L2" {
		for _, name := range clips {
			fr := p.sampled(it.Clips[name])
			frames = append(frames, fr)
			for _, f := range fr {
				img, err := loadPNG(f)
				if err != nil {
					return "", err
				}
				box = box.Union(opaqueBounds(img, cut))
			}
		}
	}
	scale := float64(p.den.Figure) / float64(max(box.Dx(), box.Dy()))
	fw, fh := int(math.Ceil(float64(box.Dx())*scale)), int(math.Ceil(float64(box.Dy())*scale))
	fx, fy, _, _ := foot(still, cut)
	meta := figureJSON{Tier: tier, Class: class, Size: [2]int{fw, fh},
		Pivot: [2]float64{round3((fx - float64(box.Min.X)) / float64(box.Dx())), round3((fy - float64(box.Min.Y)) / float64(box.Dy()))}}
	dir := "figures/" + m.ID
	if err := p.savePNG(dir+"/still.png", scaleInto(still, box, fw, fh)); err != nil {
		return "", err
	}
	if tier == "L2" {
		meta.Fps, meta.Clips = p.cfg.PackFps, map[string]clipJSON{}
		var all []string
		for i, name := range clips {
			idx := make([]int, len(frames[i]))
			for j := range idx {
				idx[j] = len(all) + j
			}
			all = append(all, frames[i]...)
			meta.Clips[name] = clipJSON{Frames: idx, Loop: p.cfg.isLoop(name)}
		}
		pages, err := p.atlas(dir, all, box, fw, fh)
		if err != nil {
			return "", err
		}
		meta.Pages, meta.Grid = pages, p.grid(fw, fh)
	}
	return tier, writeJSON(filepath.Join(p.dir, dir, "figure.json"), meta)
}

func (p *packer) portrait(it *Item, m Member, tier string) (string, error) {
	class := PortraitClass(m.Role)
	still, err := loadPNG(it.Still)
	if err != nil {
		return "", err
	}
	w, h := p.den.Portrait[0], p.den.Portrait[1]
	dir := "portraits/" + m.ID
	if _, err := p.save(dir+"/still", scaleInto(still, still.Rect, w, h)); err != nil {
		return "", err
	}
	meta := portraitJSON{Tier: tier, Class: class, Size: [2]int{w, h}}
	if tier == "L2" {
		meta.Fps, meta.Clips = p.cfg.PackFps, map[string]clipJSON{}
		var all []string
		for _, name := range PortraitClips(class) {
			fr := p.sampled(it.Clips[name])
			idx := make([]int, len(fr))
			for j := range idx {
				idx[j] = len(all) + j
			}
			all = append(all, fr...)
			meta.Clips[name] = clipJSON{Frames: idx, Loop: p.cfg.isLoop(name)}
		}
		pages, err := p.atlas(dir, all, still.Rect, w, h)
		if err != nil {
			return "", err
		}
		meta.Pages, meta.Grid = pages, p.grid(w, h)
	}
	return tier, writeJSON(filepath.Join(p.dir, dir, "portrait.json"), meta)
}

func (p *packer) die(it *Item) (string, error) {
	roll, ok := it.Clips["roll"]
	if !ok {
		return "", nil
	}
	faces := diceFaces[it.ID]
	all := append([]string{}, roll.Frames...)
	meta := diceJSON{Fps: p.cfg.PackFps, Faces: map[string][]int{}}
	for i := range roll.Frames {
		meta.Roll = append(meta.Roll, i)
	}
	for n := 1; n <= faces; n++ {
		c, ok := it.Clips[fmt.Sprintf("face_%d", n)]
		if !ok {
			return "", nil
		}
		for range c.Frames {
			meta.Faces[fmt.Sprint(n)] = append(meta.Faces[fmt.Sprint(n)], len(all)+len(meta.Faces[fmt.Sprint(n)]))
		}
		all = append(all, c.Frames...)
	}
	s := p.den.Die
	meta.Size = [2]int{s, s}
	dir := "dice/" + it.ID
	pages, err := p.atlas(dir, all, image.Rect(0, 0, 256, 256), s, s)
	if err != nil {
		return "", err
	}
	meta.Pages, meta.Grid = pages, p.grid(s, s)
	return dir + "/dice.json", writeJSON(filepath.Join(p.dir, dir, "dice.json"), meta)
}

// grid is the columns and rows of a full atlas page for frames of w×h.
func (p *packer) grid(w, h int) [2]int { return [2]int{p.cfg.AtlasMax / w, p.cfg.AtlasMax / h} }

// atlas lays frames row by row into pages of at most atlas_max × atlas_max and returns the page count.
func (p *packer) atlas(dir string, files []string, crop image.Rectangle, fw, fh int) (int, error) {
	cols, rows := p.cfg.AtlasMax/fw, p.cfg.AtlasMax/fh
	if cols < 1 || rows < 1 {
		return 0, fmt.Errorf("%s: frame %dx%d is larger than the atlas", dir, fw, fh)
	}
	per := cols * rows
	pages := (len(files) + per - 1) / per
	for pg := 0; pg < pages; pg++ {
		n := min(per, len(files)-pg*per)
		usedRows := (n + cols - 1) / cols
		usedCols := min(cols, n)
		page := image.NewNRGBA(image.Rect(0, 0, usedCols*fw, usedRows*fh))
		for i := 0; i < n; i++ {
			img, err := loadPNG(files[pg*per+i])
			if err != nil {
				return 0, err
			}
			fr := scaleInto(img, crop, fw, fh)
			x, y := (i%cols)*fw, (i/cols)*fh
			for row := 0; row < fh; row++ {
				copy(page.Pix[(y+row)*page.Stride+x*4:], fr.Pix[row*fr.Stride:row*fr.Stride+fw*4])
			}
		}
		if _, err := p.save(fmt.Sprintf("%s/atlas_%d", dir, pg), page); err != nil {
			return 0, err
		}
	}
	return pages, nil
}

// save writes rel + .webp (or .png) and returns the path inside the pack.
func (p *packer) save(rel string, img *image.NRGBA) (string, error) {
	if p.opt.Format == "png" {
		return rel + ".png", p.savePNG(rel+".png", img)
	}
	tmp := filepath.Join(p.dir, rel+".src.png")
	if err := p.savePNG(rel+".src.png", img); err != nil {
		return "", err
	}
	defer os.Remove(tmp)
	out := filepath.Join(p.dir, rel+".webp")
	cmd := exec.Command(p.opt.Cwebp, "-quiet", "-q", fmt.Sprint(p.cfg.WebpQuality), "-alpha_q", "100", "-m", "6", tmp, "-o", out)
	if b, err := cmd.CombinedOutput(); err != nil {
		return "", fmt.Errorf("cwebp %s: %w: %s", rel, err, b)
	}
	return rel + ".webp", nil
}

func (p *packer) savePNG(rel string, img image.Image) error {
	path := filepath.Join(p.dir, rel)
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	return savePNG(path, img)
}

func writeJSON(path string, v any) error {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	b, err := json.MarshalIndent(v, "", "  ")
	if err != nil {
		return err
	}
	return os.WriteFile(path, append(b, '\n'), 0o644)
}

func copyFile(from, to string) error {
	if err := os.MkdirAll(filepath.Dir(to), 0o755); err != nil {
		return err
	}
	in, err := os.Open(from)
	if err != nil {
		return err
	}
	defer in.Close()
	out, err := os.Create(to)
	if err != nil {
		return err
	}
	if _, err := io.Copy(out, in); err != nil {
		out.Close()
		return err
	}
	return out.Close()
}

// zipDir writes a reproducible zip (sorted names, fixed time, stored without compression: images are
// already compressed) and returns its sha256 and size.
func zipDir(dir, zipPath string) (PackResult, error) {
	var files []string
	err := filepath.WalkDir(dir, func(path string, e os.DirEntry, err error) error {
		if err == nil && !e.IsDir() {
			files = append(files, path)
		}
		return err
	})
	if err != nil {
		return PackResult{}, err
	}
	sort.Strings(files)
	f, err := os.Create(zipPath)
	if err != nil {
		return PackResult{}, err
	}
	zw := zip.NewWriter(f)
	stamp := time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC)
	base := filepath.Base(dir)
	for _, path := range files {
		rel, _ := filepath.Rel(dir, path)
		hdr := &zip.FileHeader{Name: base + "/" + filepath.ToSlash(rel), Method: zip.Store, Modified: stamp}
		if strings.HasSuffix(rel, ".json") {
			hdr.Method = zip.Deflate
		}
		w, err := zw.CreateHeader(hdr)
		if err != nil {
			f.Close()
			return PackResult{}, err
		}
		in, err := os.Open(path)
		if err != nil {
			f.Close()
			return PackResult{}, err
		}
		_, err = io.Copy(w, in)
		in.Close()
		if err != nil {
			f.Close()
			return PackResult{}, err
		}
	}
	if err := zw.Close(); err != nil {
		f.Close()
		return PackResult{}, err
	}
	if err := f.Close(); err != nil {
		return PackResult{}, err
	}
	raw, err := os.ReadFile(zipPath)
	if err != nil {
		return PackResult{}, err
	}
	sum := sha256.Sum256(raw)
	return PackResult{Zip: zipPath, Sha256: hex.EncodeToString(sum[:]), Bytes: int64(len(raw)),
		MB: math.Round(float64(len(raw))/1e5) / 10}, nil
}

func round3(v float64) float64 { return math.Round(v*1000) / 1000 }
