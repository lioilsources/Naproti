package progress

import (
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestWindowRatesAndDaily(t *testing.T) {
	items := []Item{
		{Size: "L", Status: Hotovo, Done: "2026-11-18T10:00"},
		{Size: "M", Status: Ceka, Done: "2026-11-20T10:00"},
		{Size: "S", Status: Todo},
	}
	now := time.Date(2026, 11, 21, 12, 0, 0, 0, time.Local)
	daily := DailyPoints(items)
	if daily[time.Date(2026, 11, 18, 0, 0, 0, 0, time.Local)] != 4 {
		t.Fatalf("daily %v", daily)
	}
	fast, slow, ok := WindowRates(daily, now)
	// windows: 18–20 = 6/3, 19–21 = 2/3
	if !ok || fast != 2 || slow < 0.66 || slow > 0.67 {
		t.Fatalf("fast %v slow %v", fast, slow)
	}
}

func TestCheckRejectsDoneWithoutEvidence(t *testing.T) {
	f := &File{Milestones: []string{"M0"}, Items: []Item{{ID: "a", Milestone: "M0", Size: "S", Status: Hotovo, Done: "2026-11-21T10:00"}}}
	if f.check() == nil {
		t.Fatal("hotovo without evidence must fail")
	}
	f.Items[0].Evidence = "go test"
	if err := f.check(); err != nil {
		t.Fatal(err)
	}
	f.Items[0].Size = "XL"
	if f.check() == nil {
		t.Fatal("unknown size must fail")
	}
}

func TestCountContentGamesAndPacks(t *testing.T) {
	root := t.TempDir()
	write := func(rel, body string) {
		p := filepath.Join(root, rel)
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(p, []byte(body), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	write("content/games/catalog.yaml", "worlds: [farma, ocean]\ngames:\n  - {id: a}\n  - {id: b}\n")
	write("packages/tg_a/lib/src/game.dart", "// a\n")
	write("packs.lock", "packs:\n  pack-farma-1-1x: abc\n")
	got := map[string]string{}
	for _, c := range countContent(root, &File{}) {
		got[c.name] = c.value
	}
	if got["Hry v katalogu"] != "2" || got["Hry hratelné (tg_<id>/game.dart)"] != "1" || got["Světy s balíčkem"] != "1" {
		t.Fatalf("counts %v", got)
	}
}
