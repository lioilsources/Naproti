package gen

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestPacksEmbedsLock(t *testing.T) {
	dir := t.TempDir()
	sha := strings.Repeat("ab", 32)
	src := "url: https://example.org/{tag}/{name}.zip\npacks:\n  pack-farma-1-1x: {sha256: " + sha + ", bytes: 12}\n"
	if err := os.WriteFile(filepath.Join(dir, "packs.lock"), []byte(src), 0o644); err != nil {
		t.Fatal(err)
	}
	o := NewOutput(dir)
	if err := Packs(o, "packs.lock"); err != nil {
		t.Fatal(err)
	}
	d := string(o.Files["packages/shared_gen/lib/src/packs.g.dart"])
	for _, want := range []string{
		"packsUrl = 'https://example.org/{tag}/{name}.zip'",
		"'pack-farma-1-1x': (sha256: '" + sha + "', bytes: 12)",
	} {
		if !strings.Contains(d, want) {
			t.Errorf("dart output lacks %q", want)
		}
	}
	Barrel(o)
	if b := string(o.Files["packages/shared_gen/lib/shared_gen.dart"]); !strings.Contains(b, "export 'src/packs.g.dart';") {
		t.Errorf("barrel lacks packs.g.dart: %s", b)
	}
	bad := "packs:\n  pack-x-1-1x: {sha256: bad, bytes: 1}\n"
	if err := os.WriteFile(filepath.Join(dir, "packs.lock"), []byte(bad), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := Packs(NewOutput(dir), "packs.lock"); err == nil {
		t.Error("missing url and bad sha256 must be an error")
	}
}
