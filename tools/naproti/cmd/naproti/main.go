// Command naproti maintains the shared layer of the Naproti repo (NAPROTI_PLAN 12).
//
//	naproti gen [--check]                          generate packages/shared_gen (Tuning, Tokens, messages, catalog)
//	naproti validate                               check content against schema/
//	naproti vectors check                          validate vector files against their specs
//	naproti vectors record --module M              re-record vectors/<M>.json with the Dart rules
//	naproti vendor --from DIR --commit C --ids a,b copy GTT rules, specs, vectors and tuning (6.3)
//	naproti progress [--tests|--check]             write plans/PROGRESS.md (--check: fail if stale)
//	naproti soak [--seeds N]                       random and AI games of every turn-based game (app/test/soak_test.dart)
//	naproti art qa --content DIR --world W         check DIR/delivery/W (specs/art-delivery.md), write DIR/qa/W/report.json
//	naproti art pack --content DIR --world W --version N [--format webp|png] [--out DIR]
//	                                               QA, then write pack-W-N-1x|2x (specs/pack.md) and their zips
//	naproti art qa|pack --content DIR --voice L [--version N] [--out DIR]
//	                                               the same for DIR/delivery/voice/L → pack-voice-L-N
package main

import (
	"errors"
	"flag"
	"fmt"
	"log/slog"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"

	"naproti/internal/art"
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
	case "art":
		if len(args) == 0 || (args[0] != "qa" && args[0] != "pack") {
			usage()
		}
		fs := flag.NewFlagSet("art "+args[0], flag.ExitOnError)
		content := fs.String("content", "", "Naproti-content checkout")
		world := fs.String("world", "", "world id from catalog.yaml, or guides")
		version := fs.Int("version", 0, "pack version (art pack)")
		format := fs.String("format", "webp", "image format in the pack: webp or png")
		out := fs.String("out", "", "pack output directory (default CONTENT/packs)")
		voice := fs.String("voice", "", "guide voice language (cs, en) instead of --world")
		_ = fs.Parse(args[1:])
		if *content != "" && *voice != "" && *world == "" {
			fail(runVoice(root, args[0], *content, *voice, *version, *out))
			return
		}
		if *content == "" || *world == "" {
			usage()
		}
		fail(runArt(root, args[0], *content, *world, *version, *format, *out))
	case "progress":
		fs := flag.NewFlagSet("progress", flag.ExitOnError)
		tests := fs.Bool("tests", false, "run every test suite and record the counts")
		check := fs.Bool("check", false, "fail when plans/PROGRESS.md is stale (writes nothing)")
		_ = fs.Parse(args)
		fail(runProgress(root, *tests, *check))
	case "soak":
		fs := flag.NewFlagSet("soak", flag.ExitOnError)
		seeds := fs.Int("seeds", 200, "games per vector config")
		_ = fs.Parse(args)
		fail(runSoak(root, *seeds))
	default:
		usage()
	}
}

func runArt(root, cmd, content, world string, version int, format, out string) error {
	cfg, err := art.LoadConfig(filepath.Join(root, art.QAPath))
	if err != nil {
		return err
	}
	cast, err := art.LoadCast(filepath.Join(content, "content", "worlds", world, "cast.yaml"))
	if err != nil {
		return err
	}
	d, err := art.Scan(filepath.Join(content, "delivery", world), world)
	if err != nil {
		return err
	}
	rep := art.QA(cfg, d, cast)
	reportPath := filepath.Join(content, "qa", world, "report.json")
	if err := art.WriteReport(reportPath, rep); err != nil {
		return err
	}
	for _, f := range rep.Findings {
		if f.Level == "error" {
			slog.Error("qa", "path", f.Path, "check", f.Check, "msg", f.Msg)
		}
	}
	slog.Info("qa", "world", world, "errors", rep.Errors, "warnings", rep.Warnings, "report", reportPath)
	if cmd == "qa" {
		if !rep.OK {
			return fmt.Errorf("QA failed with %d errors", rep.Errors)
		}
		return nil
	}
	if out == "" {
		out = filepath.Join(content, "packs")
	}
	res, err := art.Pack(cfg, d, cast, rep, art.PackOptions{Version: version, Out: out, Format: format})
	if err != nil {
		return err
	}
	fmt.Println("# packs.lock entries (send as a PR to Naproti):")
	for _, r := range res {
		if r.Warning != "" {
			slog.Warn("budget", "pack", r.Name, "msg", r.Warning)
		}
		fmt.Printf("  %s: {sha256: %s, bytes: %d}\n", r.Name, r.Sha256, r.Bytes)
	}
	return nil
}

func runVoice(root, cmd, content, lang string, version int, out string) error {
	cfg, err := art.LoadConfig(filepath.Join(root, art.QAPath))
	if err != nil {
		return err
	}
	keys, err := art.I18nKeys(filepath.Join(root, "i18n", lang+".json"))
	if err != nil {
		return err
	}
	guide, err := art.GuideKeys(root)
	if err != nil {
		return err
	}
	d, err := art.ScanVoice(filepath.Join(content, "delivery", "voice", lang), lang)
	if err != nil {
		return err
	}
	rep := art.QAVoice(cfg, d, keys, guide)
	reportPath := filepath.Join(content, "qa", "voice-"+lang, "report.json")
	if err := art.WriteReport(reportPath, rep); err != nil {
		return err
	}
	for _, f := range rep.Findings {
		if f.Level == "error" {
			slog.Error("qa", "path", f.Path, "check", f.Check, "msg", f.Msg)
		}
	}
	slog.Info("qa", "voice", lang, "lines", len(d.Lines), "errors", rep.Errors, "warnings", rep.Warnings, "report", reportPath)
	if cmd == "qa" {
		if !rep.OK {
			return fmt.Errorf("QA failed with %d errors", rep.Errors)
		}
		return nil
	}
	if out == "" {
		out = filepath.Join(content, "packs")
	}
	r, err := art.PackVoice(cfg, d, rep, version, out)
	if err != nil {
		return err
	}
	if r.Warning != "" {
		slog.Warn("budget", "pack", r.Name, "msg", r.Warning)
	}
	fmt.Println("# packs.lock entry (send as a PR to Naproti):")
	fmt.Printf("  %s: {sha256: %s, bytes: %d}\n", r.Name, r.Sha256, r.Bytes)
	return nil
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
		func() error { return gen.Reactions(o, repo.Reactions) },
		func() error { return gen.Tutorials(o, "content/games", repo.I18n) },
		func() error { return gen.Guides(o, repo.Guides, repo.Catalog, "content/games", repo.I18n) },
		func() error { return voiceLines(o, root) },
		func() error { return gen.Packs(o, repo.PacksLock) },
		func() error { gen.Barrel(o); return nil },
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
	fmt.Fprintln(os.Stderr, "usage: naproti gen [--check] | validate | vectors check | vectors record --module M | vendor --from DIR --commit C --ids a,b | progress [--tests|--check] | soak [--seeds N] | art qa|pack --content DIR (--world W | --voice L) [--version N]")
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

// runSoak plays seeded games of every turn-based game through the rules (plans/M2_DESKOVKY.md, M2-S15).
func runSoak(root string, seeds int) error {
	if seeds < 1 {
		return errors.New("soak: --seeds must be at least 1")
	}
	cmd := exec.Command("flutter", "test", "test/soak_test.dart")
	cmd.Dir = filepath.Join(root, "app")
	cmd.Env = append(os.Environ(), fmt.Sprintf("NAPROTI_SOAK_SEEDS=%d", seeds))
	cmd.Stdout, cmd.Stderr = os.Stdout, os.Stderr
	if err := cmd.Run(); err != nil {
		return fmt.Errorf("soak: %w", err)
	}
	slog.Info("soak ok", "seeds", seeds)
	return nil
}

// voiceLines writes docs/voice/lines-<lang>.tsv, the voice order for @L40S (plans/M5_PRUVODCI.md, M5-S8).
func voiceLines(o *gen.Output, root string) error {
	for _, lang := range []string{"cs", "en"} {
		lines, err := art.VoiceLines(root, lang)
		if err != nil {
			return fmt.Errorf("voice lines %s: %w", lang, err)
		}
		o.Add("docs/voice/lines-"+lang+".tsv", art.VoiceLinesTSV(lines))
	}
	return nil
}
