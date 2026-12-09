package gen

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const testCatalog = `guides: [sova]
engines:
  - {id: board, guide: sova}
worlds: [farma, ocean]
free_worlds: [%s]
games:
  - {id: dama, engine: board, turns: T, hidden: [], source: gtt, min_age: 6, minutes: 8, free: true}
  - {id: mlyn, engine: board, turns: T, hidden: [], source: gtt, min_age: 6, minutes: 6}
`

func writeCatalog(t *testing.T, free string) string {
	t.Helper()
	dir := t.TempDir()
	if err := os.WriteFile(filepath.Join(dir, "catalog.yaml"), []byte(strings.Replace(testCatalog, "%s", free, 1)), 0o644); err != nil {
		t.Fatal(err)
	}
	return dir
}

func TestCatalogFreeGamesAndWorlds(t *testing.T) {
	dir := writeCatalog(t, "farma")
	o := NewOutput(dir)
	if err := Ids(o, "catalog.yaml"); err != nil {
		t.Fatal(err)
	}
	d := string(o.Files["packages/shared_gen/lib/src/ids.g.dart"])
	for _, want := range []string{
		"minutes: 8, free: true)",
		"minAge: 6, minutes: 6),",
		"const Set<WorldId> freeWorlds = {WorldId.farma};",
	} {
		if !strings.Contains(d, want) {
			t.Errorf("ids.g.dart lacks %q", want)
		}
	}
	if _, err := LoadCatalog(writeCatalog(t, "mars"), "catalog.yaml"); err == nil {
		t.Error("an unknown free world must be an error")
	}
}
