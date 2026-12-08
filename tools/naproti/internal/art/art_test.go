package art

import (
	"encoding/json"
	"fmt"
	"image"
	"image/color"
	"image/png"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"testing"
)

const testCast = `world: farma
teams: {a: {color: "#F2EDE4"}, b: {color: "#D2553F"}}
materials: {board: dřevo, edge: dřevo}
cast:
  - {id: ovecka, team: a, role: pawn, voice: maly}
  - {id: kohout, team: a, role: king, voice: velky}
  - {id: liska, team: b, role: queen, voice: pisklavy}
`

const testSources = `licenses:
  ok-model: {commercial: true, url: "https://example.invalid/license"}
  nc-model: {commercial: false}
files:
  figures/: {model: m, workflow: figure, seed: 1, license: ok-model, fps: 16}
  portraits/: {model: m, workflow: flat, seed: 2, license: ok-model, fps: 16}
  board/: {model: m, workflow: board, seed: 3, license: ok-model}
  puzzle/: {model: m, workflow: board, seed: 4, license: ok-model}
`

func testConfig(t *testing.T) *Config {
	t.Helper()
	cfg, err := LoadConfig(filepath.Join("..", "..", "..", "..", QAPath))
	if err != nil {
		t.Fatal(err)
	}
	return cfg
}

// figureFrame draws a 1024² cut-out figure: an ellipse body 600 px tall standing at (cx, 900), raised by dy.
func figureFrame(cx, dy int, tint uint8) *image.NRGBA {
	img := image.NewNRGBA(image.Rect(0, 0, 1024, 1024))
	for y := 300; y < 900; y++ {
		for x := 300; x < 724; x++ {
			fx, fy := float64(x-512)/212, float64(y-600)/300
			if fx*fx+fy*fy <= 1 {
				img.SetNRGBA(x+cx-512, y-dy, color.NRGBA{tint, 200, 180, 255})
			}
		}
	}
	return img
}

func portraitFrame(tint uint8) *image.NRGBA {
	img := image.NewNRGBA(image.Rect(0, 0, 800, 1100))
	for i := 0; i < len(img.Pix); i += 4 {
		img.Pix[i], img.Pix[i+1], img.Pix[i+2], img.Pix[i+3] = 242, 237, 228, 255
	}
	for y := 300; y < 700; y++ {
		for x := 250; x < 550; x++ {
			img.SetNRGBA(x, y, color.NRGBA{tint, 120, 90, 255})
		}
	}
	return img
}

func writePNG(t *testing.T, path string, img image.Image) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	f, err := os.Create(path)
	if err != nil {
		t.Fatal(err)
	}
	enc := png.Encoder{CompressionLevel: png.BestSpeed}
	if err := enc.Encode(f, img); err != nil {
		t.Fatal(err)
	}
	f.Close()
}

func writeClip(t *testing.T, dir string, n int, frame func(i int) image.Image) {
	for i := 0; i < n; i++ {
		writePNG(t, filepath.Join(dir, fmt.Sprintf("%04d.png", i+1)), frame(i))
	}
}

// goodDelivery: ovecka L2 (class B, 4 clips), kohout L1, liska missing (L0); one portrait with clips; a board tile.
func goodDelivery(t *testing.T) (string, *Cast) {
	return makeDelivery(t, t.TempDir())
}

var (
	sharedOnce sync.Once
	sharedRoot string
	sharedCast *Cast
)

// sharedDelivery builds the good delivery once for the read-only tests.
func sharedDelivery(t *testing.T) (string, *Cast) {
	sharedOnce.Do(func() {
		dir, err := os.MkdirTemp("", "naproti-art-")
		if err != nil {
			t.Fatal(err)
		}
		sharedRoot, sharedCast = makeDelivery(t, dir)
	})
	return sharedRoot, sharedCast
}

func TestMain(m *testing.M) {
	code := m.Run()
	if sharedRoot != "" {
		os.RemoveAll(filepath.Dir(filepath.Dir(sharedRoot)))
	}
	os.Exit(code)
}

func makeDelivery(t *testing.T, base string) (string, *Cast) {
	t.Helper()
	root := filepath.Join(base, "delivery", "farma")
	castPath := filepath.Join(base, "cast.yaml")
	if err := os.WriteFile(castPath, []byte(testCast), 0o644); err != nil {
		t.Fatal(err)
	}
	cast, err := LoadCast(castPath)
	if err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(root, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(root, "SOURCES.yaml"), []byte(testSources), 0o644); err != nil {
		t.Fatal(err)
	}
	writePNG(t, filepath.Join(root, "figures/ovecka/still.png"), figureFrame(512, 0, 230))
	for name, n := range map[string]int{"idle": 32, "hop": 16, "cheer": 24, "sad": 24} {
		writeClip(t, filepath.Join(root, "figures/ovecka", name), n, func(i int) image.Image {
			bounce := 0
			if name == "hop" && i > 0 && i < n-1 {
				bounce = 40
			}
			return figureFrame(512, bounce, 230)
		})
	}
	writePNG(t, filepath.Join(root, "figures/kohout/still.png"), figureFrame(512, 0, 120))
	writePNG(t, filepath.Join(root, "portraits/ovecka/still.png"), portraitFrame(200))
	writeClip(t, filepath.Join(root, "portraits/ovecka/blink"), 32, func(int) image.Image { return portraitFrame(200) })
	writeClip(t, filepath.Join(root, "portraits/ovecka/wave"), 19, func(int) image.Image { return portraitFrame(200) })
	board := image.NewNRGBA(image.Rect(0, 0, 512, 512))
	for i := 0; i < len(board.Pix); i += 4 {
		board.Pix[i], board.Pix[i+1], board.Pix[i+2], board.Pix[i+3] = 232, 210, 166, 255
	}
	writePNG(t, filepath.Join(root, "board/light.png"), board)
	picture := image.NewNRGBA(image.Rect(0, 0, 1024, 1024))
	for i := 0; i < len(picture.Pix); i += 4 {
		picture.Pix[i], picture.Pix[i+1], picture.Pix[i+2], picture.Pix[i+3] = 90, 160, 220, 255
	}
	writePNG(t, filepath.Join(root, "puzzle/picture.png"), picture)
	return root, cast
}

func checks(r *Report, level string) map[string]bool {
	out := map[string]bool{}
	for _, f := range r.Findings {
		if f.Level == level {
			out[f.Check+" "+f.Path] = true
		}
	}
	return out
}

func TestQAAcceptsGoodDelivery(t *testing.T) {
	root, cast := sharedDelivery(t)
	d, err := Scan(root, "farma")
	if err != nil {
		t.Fatal(err)
	}
	r := QA(testConfig(t), d, cast)
	if !r.OK {
		t.Fatalf("expected OK, got %+v", r.Findings)
	}
	want := map[string]string{"ovecka": "L2", "kohout": "L1", "liska": "L0"}
	for id, tier := range want {
		if r.Tiers[id] != tier {
			t.Errorf("figure %s: tier %s, want %s", id, r.Tiers[id], tier)
		}
	}
	if r.Portraits["ovecka"] != "L2" || r.Portraits["kohout"] != "L0" {
		t.Errorf("portrait tiers %v", r.Portraits)
	}
	if !checks(r, "warning")["tree figures/liska"] {
		t.Errorf("missing still of liska should be a warning: %+v", r.Findings)
	}
}

func TestQAFindsProblems(t *testing.T) {
	root, cast := goodDelivery(t)
	// a stray blob next to the figure
	stray := figureFrame(512, 0, 120)
	for y := 100; y < 120; y++ {
		for x := 100; x < 120; x++ {
			stray.SetNRGBA(x, y, color.NRGBA{0, 0, 0, 255})
		}
	}
	writePNG(t, filepath.Join(root, "figures/kohout/still.png"), stray)
	// idle drifts sideways, cheer ends in another pose
	writeClip(t, filepath.Join(root, "figures/ovecka/idle"), 32, func(i int) image.Image { return figureFrame(512+i*3, 0, 230) })
	writeClip(t, filepath.Join(root, "figures/ovecka/cheer"), 24, func(i int) image.Image { return figureFrame(512, 0, uint8(100+i*5)) })
	// portrait with transparency, unknown file, non-commercial licence
	transparent := portraitFrame(200)
	transparent.Pix[3] = 0
	writePNG(t, filepath.Join(root, "portraits/ovecka/still.png"), transparent)
	writePNG(t, filepath.Join(root, "misc/notes.png"), transparent)
	src := strings.Replace(testSources, "board/: {model: m, workflow: board, seed: 3, license: ok-model}", "board/: {model: m, workflow: board, seed: 3, license: nc-model}", 1)
	if err := os.WriteFile(filepath.Join(root, "SOURCES.yaml"), []byte(src), 0o644); err != nil {
		t.Fatal(err)
	}
	d, err := Scan(root, "farma")
	if err != nil {
		t.Fatal(err)
	}
	r := QA(testConfig(t), d, cast)
	if r.OK {
		t.Fatal("expected errors")
	}
	errs := checks(r, "error")
	for _, want := range []string{
		"alpha figures/kohout/still.png",
		"seam figures/ovecka/cheer",
		"alpha portraits/ovecka/still.png",
		"tree misc/notes.png",
		"license board/light.png",
	} {
		if !errs[want] {
			t.Errorf("missing error %q in %v", want, errs)
		}
	}
	foundFoot := false
	for k := range errs {
		if strings.HasPrefix(k, "foot figures/ovecka/idle/") {
			foundFoot = true
		}
	}
	if !foundFoot {
		t.Errorf("idle drift not found: %v", errs)
	}
}

func TestPackWritesReproduciblePacks(t *testing.T) {
	root, cast := sharedDelivery(t)
	d, err := Scan(root, "farma")
	if err != nil {
		t.Fatal(err)
	}
	cfg := testConfig(t)
	r := QA(cfg, d, cast)
	out := t.TempDir()
	res, err := Pack(cfg, d, cast, r, PackOptions{Version: 1, Out: out, Format: "png"})
	if err != nil {
		t.Fatal(err)
	}
	if len(res) != 2 || res[0].Name != "pack-farma-1-1x" || res[1].Name != "pack-farma-1-2x" {
		t.Fatalf("packs %+v", res)
	}
	var fig figureJSON
	readJSON(t, filepath.Join(out, "pack-farma-1-1x/figures/ovecka/figure.json"), &fig)
	if fig.Tier != "L2" || fig.Class != "B" || fig.Fps != 12 || fig.Pages < 1 || fig.Grid[0] != 2048/fig.Size[0] {
		t.Errorf("figure.json %+v", fig)
	}
	if n := len(fig.Clips["idle"].Frames); n != 24 {
		t.Errorf("idle resampled to %d frames, want 24 (32 at 16 fps → 12 fps)", n)
	}
	if !fig.Clips["idle"].Loop || fig.Clips["hop"].Loop {
		t.Errorf("loop flags %+v", fig.Clips)
	}
	if max(fig.Size[0], fig.Size[1]) != 256 {
		t.Errorf("1x frame %v, longer side must be 256", fig.Size)
	}
	if fig.Pivot[1] < 0.95 || fig.Pivot[0] < 0.45 || fig.Pivot[0] > 0.55 {
		t.Errorf("pivot %v should be bottom centre", fig.Pivot)
	}
	var w worldJSON
	readJSON(t, filepath.Join(out, "pack-farma-1-2x/world.json"), &w)
	if w.Tiers["kohout"] != "L1" || w.Tiers["liska"] != "L0" || w.Slots["board.light"] != "board/light.png" || w.Slots["puzzle.picture"] != "puzzle/picture.png" || w.Density != "2x" {
		t.Errorf("world.json %+v", w)
	}
	again, err := Pack(cfg, d, cast, r, PackOptions{Version: 1, Out: t.TempDir(), Format: "png"})
	if err != nil {
		t.Fatal(err)
	}
	if again[0].Sha256 != res[0].Sha256 {
		t.Errorf("pack is not reproducible: %s vs %s", again[0].Sha256, res[0].Sha256)
	}
}

func TestPackWebp(t *testing.T) {
	if _, err := exec.LookPath("cwebp"); err != nil {
		t.Skip("cwebp not installed")
	}
	root, cast := goodDelivery(t)
	// L1 only keeps cwebp fast; atlases go through the same encoder.
	for _, dir := range []string{"figures/ovecka/idle", "figures/ovecka/hop", "figures/ovecka/cheer", "figures/ovecka/sad", "portraits/ovecka/blink", "portraits/ovecka/wave"} {
		if err := os.RemoveAll(filepath.Join(root, dir)); err != nil {
			t.Fatal(err)
		}
	}
	d, err := Scan(root, "farma")
	if err != nil {
		t.Fatal(err)
	}
	cfg := testConfig(t)
	out := t.TempDir()
	if _, err := Pack(cfg, d, cast, QA(cfg, d, cast), PackOptions{Version: 3, Out: out}); err != nil {
		t.Fatal(err)
	}
	for _, f := range []string{"figures/ovecka/still.png", "figures/ovecka/figure.json", "portraits/ovecka/still.webp", "board/light.webp"} {
		if _, err := os.Stat(filepath.Join(out, "pack-farma-3-1x", f)); err != nil {
			t.Error(err)
		}
	}
	if m, _ := filepath.Glob(filepath.Join(out, "pack-farma-3-1x", "**", "*.src.png")); len(m) > 0 {
		t.Errorf("temporary files left: %v", m)
	}
}

func TestPackBudget(t *testing.T) {
	root, cast := sharedDelivery(t)
	d, err := Scan(root, "farma")
	if err != nil {
		t.Fatal(err)
	}
	cfg := testConfig(t)
	r := QA(cfg, d, cast)
	if res, err := Pack(cfg, d, cast, r, PackOptions{Version: 1, Out: t.TempDir(), Format: "png"}); err != nil {
		t.Fatal(err)
	} else {
		for _, p := range res {
			if p.Warning != "" || p.BudgetMB != cfg.BudgetMB[strings.TrimPrefix(p.Name, "pack-farma-1-")] {
				t.Errorf("%s within budget: %+v", p.Name, p)
			}
		}
	}
	// Over the 1x/2x target: packed with a warning.
	tight := *cfg
	tight.BudgetMB = map[string]float64{"1x": 0, "2x": 0, "max": 45}
	res, err := Pack(&tight, d, cast, r, PackOptions{Version: 1, Out: t.TempDir(), Format: "png"})
	if err != nil {
		t.Fatal(err)
	}
	for _, p := range res {
		if !strings.Contains(p.Warning, "over the target") {
			t.Errorf("%s over target needs a warning: %+v", p.Name, p)
		}
	}
	// Over the hard limit: refused.
	tight.BudgetMB = map[string]float64{"1x": 0, "2x": 0, "max": 0}
	if _, err := Pack(&tight, d, cast, r, PackOptions{Version: 1, Out: t.TempDir(), Format: "png"}); err == nil || !strings.Contains(err.Error(), "hard limit") {
		t.Errorf("pack over the hard limit must fail, got %v", err)
	}
}

func TestPackRefusesFailedQA(t *testing.T) {
	if _, err := Pack(testConfig(t), &Delivery{}, &Cast{}, &Report{Errors: 1}, PackOptions{Version: 1}); err == nil {
		t.Fatal("pack must refuse a delivery with QA errors")
	}
}

func readJSON(t *testing.T, path string, v any) {
	t.Helper()
	raw, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	if err := json.Unmarshal(raw, v); err != nil {
		t.Fatal(err)
	}
}
