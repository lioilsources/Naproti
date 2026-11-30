// Command naproti maintains the shared layer of the Naproti repo (NAPROTI_PLAN 12).
//
//	naproti gen [--check]                          generate packages/shared_gen (Tuning, Tokens, messages, catalog)
//	naproti validate                               check content against schema/
//	naproti vectors check                          validate vector files against their specs
//	naproti vectors record --module M              re-record vectors/<M>.json with the Dart rules
//	naproti vendor --from DIR --commit C --ids a,b copy GTT rules, specs, vectors and tuning (6.3)
//	naproti progress [--tests|--check]             write plans/PROGRESS.md (--check: fail if stale)
package main

import (
	"errors"
	"flag"
	"fmt"
	"log/slog"
	"os"
	"path/filepath"
	"strings"
	"time"

	"naproti/internal/gen"
	"naproti/internal/progress"
	"naproti/internal/repo"
	"naproti/internal/validate"
	"naproti/internal/vectors"
	"naproti/internal/vendor"
)

func main() {
	if len(os.Args) < 2 {
		usage()
	}
	root, err := repo.Root()
	if err != nil {
		fail(err)
	}
	args := os.Args[2:]
	switch os.Args[1] {
	case "gen":
		fs := flag.NewFlagSet("gen", flag.ExitOnError)
		check := fs.Bool("check", false, "compare with the committed files instead of writing")
		_ = fs.Parse(args)
		fail(runGen(root, *check))
	case "validate":
		failAll(validate.Run(root))
		slog.Info("validate ok")
	case "vectors":
		if len(args) == 0 {
			usage()
		}
		switch args[0] {
		case "check":
			failAll(vectors.Check(root))
			slog.Info("vectors ok")
		case "record":
			fs := flag.NewFlagSet("record", flag.ExitOnError)
			module := fs.String("module", "", "game id, e.g. dama")
			_ = fs.Parse(args[1:])
			fail(vectors.Record(root, *module))
		default:
			usage()
		}
	case "vendor":
		fs := flag.NewFlagSet("vendor", flag.ExitOnError)
		from := fs.String("from", "", "GTT checkout (read with git show, never modified)")
		commit := fs.String("commit", "", "GTT commit to copy from")
		ids := fs.String("ids", "", "comma-separated game ids")
		_ = fs.Parse(args)
		if *from == "" || *commit == "" || *ids == "" {
			usage()
		}
		fail(vendor.Run(root, vendor.Source{Dir: *from, Commit: *commit}, strings.Split(*ids, ",")))
	case "progress":
		fs := flag.NewFlagSet("progress", flag.ExitOnError)
		tests := fs.Bool("tests", false, "run every test suite and record the counts")
		check := fs.Bool("check", false, "fail when plans/PROGRESS.md is stale (writes nothing)")
		_ = fs.Parse(args)
		fail(runProgress(root, *tests, *check))
	default:
		usage()
	}
}

func runProgress(root string, tests, check bool) error {
	now := time.Now()
	if tests && !check {
		total, pass, err := progress.RunTests(root)
		if err != nil {
			return err
		}
		if err := progress.SetTests(root, total, pass, now); err != nil {
			return err
		}
		slog.Info("tests", "total", total, "passing", pass)
	}
	f, err := progress.Load(root)
	if err != nil {
		return err
	}
	md, err := progress.Render(root, f, now)
	if err != nil {
		return err
	}
	out := filepath.Join(root, "plans", "PROGRESS.md")
	if check {
		old, err := os.ReadFile(out)
		if err != nil {
			return err
		}
		if stripDate(string(old)) != stripDate(md) {
			return fmt.Errorf("plans/PROGRESS.md is stale: run naproti progress")
		}
		slog.Info("progress --check ok")
		return nil
	}
	if err := os.WriteFile(out, []byte(md), 0o644); err != nil {
		return err
	}
	slog.Info("progress", "file", "plans/PROGRESS.md")
	return nil
}

// stripDate drops the lines that change with the clock alone (date stamp, tempo, estimate).
func stripDate(s string) string {
	var keep []string
	skip := false
	for _, l := range strings.Split(s, "\n") {
		switch {
		case strings.HasPrefix(l, "Stav k "):
			continue
		case strings.HasPrefix(l, "## Tempo"), strings.HasPrefix(l, "## Odhad"), strings.HasPrefix(l, "## Čeká na Ol1na"):
			skip = true
		case strings.HasPrefix(l, "## "):
			skip = false
		}
		if !skip {
			keep = append(keep, l)
		}
	}
	return strings.Join(keep, "\n")
}

func runGen(root string, check bool) error {
	o := gen.NewOutput(root)
	o.Own("packages/shared_gen/lib/src")
	steps := []func() error{
		func() error { return gen.Tuning(o, repo.Tuning) },
		func() error { return gen.Tokens(o, repo.Tokens) },
		func() error { return gen.I18n(o, repo.I18n) },
		func() error { return gen.Ids(o, repo.Catalog) },
	}
	for _, s := range steps {
		if err := s(); err != nil {
			return err
		}
	}
	if !check {
		if err := o.Write(); err != nil {
			return err
		}
		slog.Info("gen", "files", len(o.Files))
		return nil
	}
	bad, err := o.Check()
	if err != nil {
		return err
	}
	if len(bad) > 0 {
		return fmt.Errorf("generated code is out of date, run `naproti gen`:\n  %s", strings.Join(bad, "\n  "))
	}
	slog.Info("gen --check ok", "files", len(o.Files))
	return nil
}

func usage() {
	fmt.Fprintln(os.Stderr, "usage: naproti gen [--check] | validate | vectors check | vectors record --module M | vendor --from DIR --commit C --ids a,b | progress [--tests|--check]")
	os.Exit(2)
}

func fail(err error) {
	if err != nil {
		slog.Error("naproti failed", "err", err)
		os.Exit(1)
	}
}

func failAll(errs []error) {
	if len(errs) > 0 {
		fail(errors.Join(errs...))
	}
}
