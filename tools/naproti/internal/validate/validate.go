// Package validate checks shared content against the JSON Schemas in schema/.
package validate

import (
	"bytes"
	"encoding/json"
	"fmt"
	"naproti/internal/art"
	"os"
	"path/filepath"
	"strings"

	"github.com/santhosh-tekuri/jsonschema/v6"
	"gopkg.in/yaml.v3"

	"naproti/internal/gen"
	"naproti/internal/repo"
)

// Target is a set of instance files checked against one schema.
type Target struct {
	Schema string
	Glob   string
}

var Targets = []Target{
	{"vector.schema.json", repo.Vectors + "/*.json"},
	{"vector.schema.json", repo.GTTVectors + "/*.json"},
	{"catalog.schema.json", repo.Catalog},
	{"reactions.schema.json", repo.Reactions},
	{"tutorial.schema.json", "content/games/*/tutorial.yaml"},
	{"guides.schema.json", repo.Guides},
	{"comments.schema.json", "content/games/*/comments.yaml"},
}

// Load reads JSON or YAML into the generic form jsonschema expects.
func Load(path string) (any, error) {
	b, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	if strings.HasSuffix(path, ".yaml") || strings.HasSuffix(path, ".yml") {
		var v any
		if err := yaml.Unmarshal(b, &v); err != nil {
			return nil, err
		}
		if b, err = json.Marshal(v); err != nil {
			return nil, err
		}
	}
	return jsonschema.UnmarshalJSON(bytes.NewReader(b))
}

// Run validates every target; it returns one error per invalid file.
func Run(root string, only ...string) []error {
	c := jsonschema.NewCompiler()
	var errs []error
	for _, t := range Targets {
		if len(only) > 0 && !contains(only, t.Schema) {
			continue
		}
		sch, err := c.Compile(filepath.Join(root, repo.Schema, t.Schema))
		if err != nil {
			errs = append(errs, fmt.Errorf("%s: %w", t.Schema, err))
			continue
		}
		files, _ := filepath.Glob(filepath.Join(root, t.Glob))
		for _, f := range files {
			rel, _ := filepath.Rel(root, f)
			inst, err := Load(f)
			if err != nil {
				errs = append(errs, fmt.Errorf("%s: %w", rel, err))
				continue
			}
			if err := sch.Validate(inst); err != nil {
				errs = append(errs, fmt.Errorf("%s: %v", rel, err))
			}
		}
	}
	if len(only) == 0 {
		if _, err := gen.LoadCatalog(root, repo.Catalog); err != nil {
			errs = append(errs, err)
		}
		if _, err := art.LoadConfig(filepath.Join(root, art.QAPath)); err != nil {
			errs = append(errs, err)
		}
	}
	return errs
}

func contains(xs []string, x string) bool {
	for _, v := range xs {
		if v == x {
			return true
		}
	}
	return false
}
