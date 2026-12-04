package vendor

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestRewriteOnlyGameDart(t *testing.T) {
	in := []byte("import 'dart:io';\nimport 'package:mg_dama/mg_dama.dart';\nimport 'package:rules_core/vector_test_support.dart';\nTuningMinigamesDama t;\n" +
		"void main() {\n  test('x', () {});\n\n  final vectors = File('$repoRoot/vectors/dama.json').existsSync();\n  test(\n    'vectors/dama.json',\n    () => expect(1, 1),\n  );\n}\n")
	got := string(Rewrite(Entry{To: "packages/tg_dama/test/gtt_rules_test.dart"}, in))
	for _, want := range []string{"package:tg_dama/tg_dama.dart", "TuningGamesDama", "test('x', () {});\n}\n"} {
		if !strings.Contains(got, want) {
			t.Errorf("rewrite lacks %q:\n%s", want, got)
		}
	}
	for _, gone := range []string{"dart:io", "vector_test_support", "final vectors"} {
		if strings.Contains(got, gone) {
			t.Errorf("rewrite keeps %q:\n%s", gone, got)
		}
	}
	if string(Rewrite(Entry{To: "packages/rules_core/lib/x.dart"}, in)) != string(in) {
		t.Error("shared packages must stay unchanged")
	}
}

func TestMergeTuningCopiesBlock(t *testing.T) {
	p := filepath.Join(t.TempDir(), "tuning.yaml")
	if err := os.WriteFile(p, []byte("table:\n  tilt_deg: 16\ngames: {}\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	gtt := []byte("minigames:\n  dama:\n    quiet_limit: 50  # draw\n  other:\n    x: 1\n")
	if err := MergeTuning(p, gtt, []string{"dama"}); err != nil {
		t.Fatal(err)
	}
	b, _ := os.ReadFile(p)
	s := string(b)
	if !strings.Contains(s, "games:\n  dama:\n    quiet_limit: 50 # draw") || strings.Contains(s, "other") {
		t.Fatalf("merged tuning:\n%s", s)
	}
	if err := MergeTuning(p, gtt, []string{"nope"}); err == nil {
		t.Error("missing block must fail")
	}
}

func TestMergeTuningKeepsLocalKeys(t *testing.T) {
	p := filepath.Join(t.TempDir(), "tuning.yaml")
	if err := os.WriteFile(p, []byte("games:\n  dama:\n    quiet_limit: 40\n    flip_ms: 320\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	gtt := []byte("minigames:\n  dama:\n    quiet_limit: 50\n")
	if err := MergeTuning(p, gtt, []string{"dama"}); err != nil {
		t.Fatal(err)
	}
	b, _ := os.ReadFile(p)
	if s := string(b); !strings.Contains(s, "quiet_limit: 50") || !strings.Contains(s, "flip_ms: 320") {
		t.Fatalf("a re-vendor must update GTT keys and keep ours:\n%s", s)
	}
}

func TestManifestHasNoLocalPaths(t *testing.T) {
	md := Manifest("95f260d0000000", []string{"dama"}, []Entry{{From: "a", To: "b", SHA256: strings.Repeat("ab", 32)}})
	if !strings.Contains(md, "`95f260d0000000`") || !strings.Contains(md, "| `a` | `b` |") {
		t.Fatalf("manifest:\n%s", md)
	}
}

func TestWithVendoredKeepsEarlierGames(t *testing.T) {
	root := t.TempDir()
	if err := os.WriteFile(filepath.Join(root, "VENDORED.md"), []byte("# x\n\n- Hry: dama\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	got := strings.Join(WithVendored(root, []string{"kostky", "dama"}), ",")
	if got != "dama,kostky" {
		t.Fatalf("got %s", got)
	}
	if got := strings.Join(WithVendored(t.TempDir(), []string{"dama"}), ","); got != "dama" {
		t.Fatalf("without VENDORED.md: %s", got)
	}
}

func TestRewriteKeepsSharedPhysics(t *testing.T) {
	in := []byte("import 'package:mg_physics/mg_physics.dart';\nimport 'package:mg_hokej/mg_hokej.dart';\n")
	got := string(Rewrite(Entry{To: "packages/tg_hokej/lib/src/rules.dart"}, in))
	if !strings.Contains(got, "package:mg_physics/mg_physics.dart") || !strings.Contains(got, "package:tg_hokej/tg_hokej.dart") {
		t.Fatalf("got %q", got)
	}
}

func TestRewriteKeepsTuningReadsInTests(t *testing.T) {
	src := "import 'dart:io';\n\nimport 'package:mg_x/mg_x.dart';\nimport 'package:rules_core/vector_test_support.dart';\n\n" +
		"void main() {\n  final tuning = Tuning.fromYaml(File('$repoRoot/content/tuning.yaml').readAsStringSync());\n" +
		"  final cfg = XConfig.fromTuning(tuning.minigames.x);\n}\n"
	got := string(Rewrite(Entry{To: "packages/tg_x/test/gtt_rules_test.dart"}, []byte(src)))
	for _, want := range []string{"import 'dart:io';", "package:table_api/vector_test_support.dart' show repoRoot", "tuning.games.x", "package:tg_x/tg_x.dart"} {
		if !strings.Contains(got, want) {
			t.Errorf("missing %q in:\n%s", want, got)
		}
	}
	plain := "import 'dart:io';\nimport 'package:rules_core/vector_test_support.dart';\n\nvoid main() {}\n"
	if got := string(Rewrite(Entry{To: "packages/tg_x/test/gtt_rules_test.dart"}, []byte(plain))); strings.Contains(got, "import") {
		t.Errorf("unused imports must go:\n%s", got)
	}
}
