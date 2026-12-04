package gen

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestNames(t *testing.T) {
	for in, want := range map[string]string{"view_width_m": "viewWidthM", "top_default": "topDefault", "m0_coupe": "m0Coupe", "class": "class_"} {
		if got := Field(in); got != want {
			t.Errorf("Field(%q) = %q, want %q", in, got, want)
		}
	}
	if Pascal("lanes_by_class") != "LanesByClass" {
		t.Error("Pascal")
	}
}

func TestColorARGB(t *testing.T) {
	if c, _ := colorARGB("#1C1C22"); c != 0xFF1C1C22 {
		t.Errorf("rgb: %08X", c)
	}
	if c, _ := colorARGB("#15151BAA"); c != 0xAA15151B {
		t.Errorf("rgba: %08X", c)
	}
	if _, ok := colorARGB("red"); ok {
		t.Error("named colours must be rejected")
	}
}

func TestTuningTypesFromLiterals(t *testing.T) {
	dir := t.TempDir()
	src := "a_b: 1\nc: 2.5\nm: {x: 1.0, y: 2.0}  # doc\nl: [1.0, 2.0]\n"
	if err := os.WriteFile(filepath.Join(dir, "t.yaml"), []byte(src), 0o644); err != nil {
		t.Fatal(err)
	}
	o := NewOutput(dir)
	if err := Tuning(o, "t.yaml"); err != nil {
		t.Fatal(err)
	}
	d := string(o.Files["packages/shared_gen/lib/src/tuning.g.dart"])
	for _, want := range []string{"int aB;", "double c;", "final TuningM m;", "List<double> l;", "/// doc", "double? operator []"} {
		if !strings.Contains(d, want) {
			t.Errorf("dart output lacks %q", want)
		}
	}
	if err := os.WriteFile(filepath.Join(dir, "t.yaml"), []byte("l: [1, 2.0]\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := Tuning(NewOutput(dir), "t.yaml"); err == nil {
		t.Error("mixed int/float list must be an error")
	}
}

func TestCheckReportsDriftAndStaleFiles(t *testing.T) {
	dir := t.TempDir()
	o := NewOutput(dir)
	o.Own("gen")
	o.Add("gen/a.txt", []byte("A"))
	if err := o.Write(); err != nil {
		t.Fatal(err)
	}
	if bad, _ := o.Check(); len(bad) != 0 {
		t.Fatalf("fresh output reported %v", bad)
	}
	_ = os.WriteFile(filepath.Join(dir, "gen", "a.txt"), []byte("B"), 0o644)
	_ = os.WriteFile(filepath.Join(dir, "gen", "old.txt"), []byte("x"), 0o644)
	bad, _ := o.Check()
	if len(bad) != 2 {
		t.Fatalf("want differs + stale, got %v", bad)
	}
}

func TestTokenMapGroups(t *testing.T) {
	dir := t.TempDir()
	src := `{"color": {"paint": {"$map": true, "red_one": "#D7263D", "teal": "#2BA6A0"}, "x": "#000000"}}`
	if err := os.WriteFile(filepath.Join(dir, "t.json"), []byte(src), 0o644); err != nil {
		t.Fatal(err)
	}
	o := NewOutput(dir)
	if err := Tokens(o, "t.json"); err != nil {
		t.Fatal(err)
	}
	d := string(o.Files["packages/shared_gen/lib/src/tokens.g.dart"])
	if !strings.Contains(d, "static const Map<String, int> colorPaint = {'red_one': 0xFFD7263D, 'teal': 0xFF2BA6A0};") {
		t.Errorf("dart map missing:\n%s", d)
	}
	bad := `{"color": {"paint": {"$map": true, "a": "red"}}}`
	if err := os.WriteFile(filepath.Join(dir, "t.json"), []byte(bad), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := Tokens(NewOutput(dir), "t.json"); err == nil {
		t.Error("non-colour map entry must be an error")
	}
}

func TestCatalogChecksRows(t *testing.T) {
	dir := t.TempDir()
	write := func(s string) {
		if err := os.WriteFile(filepath.Join(dir, "c.yaml"), []byte(s), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	head := "guides: [sova]\nworlds: [farma]\nengines: [{id: board, guide: sova}]\n"
	write(head + "games:\n  - {id: dama, engine: board, turns: T, source: gtt, min_age: 6, minutes: 8}\n")
	o := NewOutput(dir)
	if err := Ids(o, "c.yaml"); err != nil {
		t.Fatal(err)
	}
	d := string(o.Files["packages/shared_gen/lib/src/ids.g.dart"])
	for _, want := range []string{"enum GameId", "dama('dama')", "turns: TurnKind.t", "fromGtt: true", "EngineId.board: GuideId.sova"} {
		if !strings.Contains(d, want) {
			t.Errorf("output lacks %q", want)
		}
	}
	write(head + "games:\n  - {id: x, engine: dice, turns: T, source: new, min_age: 6, minutes: 8}\n")
	if err := Ids(NewOutput(dir), "c.yaml"); err == nil {
		t.Error("unknown engine must be an error")
	}
	write(head + "games:\n  - {id: x, engine: board, turns: Q, source: new, min_age: 6, minutes: 8}\n")
	if err := Ids(NewOutput(dir), "c.yaml"); err == nil {
		t.Error("unknown turns must be an error")
	}
}

func TestReactionsTable(t *testing.T) {
	root := t.TempDir()
	if err := os.MkdirAll(filepath.Join(root, "content"), 0o755); err != nil {
		t.Fatal(err)
	}
	src := "captured:\n  actor: {clip: hit, bubble: star}\n  guide: {line: capture, chance: 30}\n  priority: 8\nidle:\n  pair_adjacent: {clip: talk, bubbles: [question, heart], babble: true}\n  priority: 1\n"
	if err := os.WriteFile(filepath.Join(root, "content", "reactions.yaml"), []byte(src), 0o644); err != nil {
		t.Fatal(err)
	}
	o := NewOutput(root)
	if err := Reactions(o, "content/reactions.yaml"); err != nil {
		t.Fatal(err)
	}
	got := string(o.Files["packages/shared_gen/lib/src/reactions.g.dart"])
	for _, want := range []string{
		"'captured': ReactionRow(8, {",
		"'actor': ReactionSpec(clip: 'hit', bubble: 'star'),",
		"'guide': ReactionSpec(line: 'capture', chance: 30),",
		"'pair_adjacent': ReactionSpec(clip: 'talk', bubbles: ['question', 'heart'], babble: true),",
	} {
		if !strings.Contains(got, want) {
			t.Errorf("missing %q in\n%s", want, got)
		}
	}
}

func TestTutorialsNeedKnownTexts(t *testing.T) {
	root := t.TempDir()
	for _, d := range []string{"content/games/x", "i18n"} {
		if err := os.MkdirAll(filepath.Join(root, d), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	tut := "guide: sova\nsteps:\n  - say: x_t1\n    setup: {sheep: [56, 58], turn: a}\n    expect: {by: a, piece: sheep}\n    highlight: legal\n"
	if err := os.WriteFile(filepath.Join(root, "content/games/x/tutorial.yaml"), []byte(tut), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(root, "i18n/en.json"), []byte(`{"x_t1": "Go."}`), 0o644); err != nil {
		t.Fatal(err)
	}
	o := NewOutput(root)
	if err := Tutorials(o, "content/games", "i18n"); err != nil {
		t.Fatal(err)
	}
	got := string(o.Files["packages/shared_gen/lib/src/tutorials.g.dart"])
	want := "TutorialStep(say: MessageKey.xT1, setup: {'sheep': [56, 58], 'turn': 'a'}, expect: {'by': 'a', 'piece': 'sheep'}, highlight: 'legal'),"
	if !strings.Contains(got, want) {
		t.Errorf("missing %q in\n%s", want, got)
	}
	if err := os.WriteFile(filepath.Join(root, "i18n/en.json"), []byte(`{}`), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := Tutorials(NewOutput(root), "content/games", "i18n"); err == nil {
		t.Error("a say key missing from i18n must fail")
	}
}

func TestGuidesPoolsAndGameLines(t *testing.T) {
	root := t.TempDir()
	for _, d := range []string{"content/games/x", "i18n"} {
		if err := os.MkdirAll(filepath.Join(root, d), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	write := func(p, s string) {
		if err := os.WriteFile(filepath.Join(root, p), []byte(s), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	write("content/games/catalog.yaml", "guides: [sova]\ngames:\n  - {id: x}\n")
	write("content/guides.yaml", "pools:\n  sova: {won: 1, \"rolled.special\": 1}\n")
	write("content/games/x/comments.yaml", "won.a: 2\n")
	write("i18n/en.json", `{"guide_sova_won_1": "a", "guide_sova_rolled_special_1": "b", "x_comment_won_a_1": "c", "x_comment_won_a_2": "d"}`)
	run := func(o *Output) error {
		return Guides(o, "content/guides.yaml", "content/games/catalog.yaml", "content/games", "i18n")
	}
	o := NewOutput(root)
	if err := run(o); err != nil {
		t.Fatal(err)
	}
	got := string(o.Files["packages/shared_gen/lib/src/guides.g.dart"])
	for _, want := range []string{
		"'rolled.special': [MessageKey.guideSovaRolledSpecial1],",
		"GameId.x: {\n    'won.a': [MessageKey.xCommentWonA1, MessageKey.xCommentWonA2],",
	} {
		if !strings.Contains(got, want) {
			t.Errorf("missing %q in\n%s", want, got)
		}
	}
	write("content/games/x/comments.yaml", "won.a: 3\n")
	if run(NewOutput(root)) == nil {
		t.Error("a line missing from i18n must fail")
	}
	write("content/games/x/comments.yaml", "jumped: 1\n")
	if run(NewOutput(root)) == nil {
		t.Error("a label that is no GameEventType must fail")
	}
	write("content/games/x/comments.yaml", "won.a: 2\n")
	write("content/guides.yaml", "pools: {}\n")
	if run(NewOutput(root)) == nil {
		t.Error("a guide without a pool must fail")
	}
}
