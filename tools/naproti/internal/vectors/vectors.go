// Package vectors checks rules vector files and re-records them with the Dart rules (NAPROTI_PLAN 6, 14).
//
// vectors/<id>.json belong to specs/games/<id>.md (or specs/<id>.md, e.g. prng); vectors/gtt/<id>.json
// are vendored from GTT and belong to the untouched specs/games/<id>.gtt.md.
package vectors

import (
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"

	"naproti/internal/repo"
	"naproti/internal/validate"
)

type File struct {
	Module      string `json:"module"`
	SpecVersion int    `json:"specVersion"`
	Cases       []struct {
		Name string `json:"name"`
	} `json:"cases"`
}

// Check validates every vector file and that its module and spec version match specs/.
func Check(root string) []error {
	errs := validate.Run(root, "vector.schema.json")
	for _, set := range []struct {
		dir string
		gtt bool
	}{{repo.Vectors, false}, {repo.GTTVectors, true}} {
		files, _ := filepath.Glob(filepath.Join(root, set.dir, "*.json"))
		for _, f := range files {
			rel, _ := filepath.Rel(root, f)
			errs = append(errs, checkFile(root, f, rel, set.gtt)...)
		}
	}
	return errs
}

func checkFile(root, path, rel string, gtt bool) []error {
	b, err := os.ReadFile(path)
	if err != nil {
		return []error{err}
	}
	var v File
	if err := json.Unmarshal(b, &v); err != nil {
		return []error{fmt.Errorf("%s: %w", rel, err)}
	}
	var errs []error
	if want := strings.TrimSuffix(filepath.Base(path), ".json"); v.Module != want {
		errs = append(errs, fmt.Errorf("%s: module %q must match the file name", rel, v.Module))
	}
	seen := map[string]bool{}
	for _, c := range v.Cases {
		if seen[c.Name] {
			errs = append(errs, fmt.Errorf("%s: duplicate case %q", rel, c.Name))
		}
		seen[c.Name] = true
	}
	if sv, err := SpecVersion(root, v.Module, gtt); err != nil {
		errs = append(errs, err)
	} else if sv != v.SpecVersion {
		errs = append(errs, fmt.Errorf("%s: specVersion %d, spec says %d", rel, v.SpecVersion, sv))
	}
	return errs
}

// SpecPaths lists where the spec of a module may live.
func SpecPaths(root, module string, gtt bool) []string {
	if gtt {
		return []string{filepath.Join(root, repo.GameSpecs, module+".gtt.md")}
	}
	return []string{filepath.Join(root, repo.GameSpecs, module+".md"), filepath.Join(root, repo.Specs, module+".md")}
}

// SpecVersion reads the first "version: N" line of the module's spec.
func SpecVersion(root, module string, gtt bool) (int, error) {
	for _, p := range SpecPaths(root, module, gtt) {
		b, err := os.ReadFile(p)
		if err != nil {
			continue
		}
		return ParseVersion(string(b), p)
	}
	return 0, fmt.Errorf("vectors %s: no spec in %v", module, SpecPaths("", module, gtt))
}

// ParseVersion finds "version: N" (bold markers allowed) in a spec text.
func ParseVersion(text, name string) (int, error) {
	for _, l := range strings.Split(text, "\n") {
		l = strings.ReplaceAll(l, "*", "")
		if i := strings.Index(l, "version:"); i >= 0 {
			var v int
			if _, err := fmt.Sscanf(strings.TrimSpace(l[i+len("version:"):]), "%d", &v); err == nil {
				return v, nil
			}
		}
	}
	return 0, fmt.Errorf("%s: no `version: N` line", name)
}

// Record replays vectors/<module>.json with the Dart rules and rewrites the states in place: it runs
// the vector test of packages/tg_<module> with NAPROTI_RECORD=1 (table_api/vector_test_support.dart).
// Vendored GTT vectors are never re-recorded: they are the check that the copy did not break.
func Record(root, module string) error {
	file := filepath.Join(root, repo.Vectors, module+".json")
	if _, err := os.Stat(file); err != nil {
		return fmt.Errorf("%s missing: write the cases (config, seed, actions) first: %w", file, err)
	}
	cmd := exec.Command("flutter", "test", "test/vectors_test.dart")
	cmd.Dir = filepath.Join(root, "packages", "tg_"+module)
	cmd.Env = append(os.Environ(), "NAPROTI_RECORD=1")
	cmd.Stdout, cmd.Stderr = os.Stdout, os.Stderr
	if err := cmd.Run(); err != nil {
		return fmt.Errorf("record %s: %w", module, err)
	}
	return nil
}
