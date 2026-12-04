// Package repo locates the Naproti repository root and its well-known paths.
package repo

import (
	"fmt"
	"os"
	"path/filepath"
)

// Root walks up from the working directory to the directory holding tools/naproti/go.mod.
func Root() (string, error) {
	dir, err := os.Getwd()
	if err != nil {
		return "", err
	}
	for {
		if _, err := os.Stat(filepath.Join(dir, "tools", "naproti", "go.mod")); err == nil {
			return dir, nil
		}
		parent := filepath.Dir(dir)
		if parent == dir {
			return "", fmt.Errorf("tools/naproti/go.mod not found above the working directory; run naproti inside the repo")
		}
		dir = parent
	}
}

// Well-known paths relative to the root.
const (
	Tuning     = "content/tuning.yaml"
	Catalog    = "content/games/catalog.yaml"
	Reactions  = "content/reactions.yaml"
	Guides     = "content/guides.yaml"
	I18n       = "i18n"
	Tokens     = "design/tokens.json"
	Schema     = "schema"
	Specs      = "specs"
	GameSpecs  = "specs/games"
	Vectors    = "vectors"
	GTTVectors = "vectors/gtt"
	Assets     = "assets"
	DartGen    = "packages/shared_gen"
	PacksLock  = "packs.lock"
	Vendored   = "VENDORED.md"
)
