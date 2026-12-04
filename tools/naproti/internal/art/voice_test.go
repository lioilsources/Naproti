package art

import (
	"bytes"
	"encoding/binary"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// fakeOgg builds an Ogg stream with an identification page and one data page ending at [samples].
func fakeOgg(codec string, rate int, samples int64) []byte {
	var ident []byte
	if codec == "opus" {
		ident = append([]byte("OpusHead"), 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0)
		binary.LittleEndian.PutUint16(ident[10:], 312)
	} else {
		ident = append([]byte("\x01vorbis"), make([]byte, 23)...)
		binary.LittleEndian.PutUint32(ident[12:], uint32(rate))
	}
	page := func(granule int64, data []byte) []byte {
		var b bytes.Buffer
		b.WriteString("OggS")
		b.Write([]byte{0, 0})
		_ = binary.Write(&b, binary.LittleEndian, granule)
		b.Write(make([]byte, 12))
		b.WriteByte(1)
		b.WriteByte(byte(len(data)))
		b.Write(data)
		return b.Bytes()
	}
	return append(page(0, ident), page(samples, []byte("audio"))...)
}

func writeOgg(t *testing.T, path string, seconds float64) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, fakeOgg("vorbis", 22050, int64(seconds*22050)), 0o644); err != nil {
		t.Fatal(err)
	}
}

func TestReadOgg(t *testing.T) {
	v, err := parseOgg(fakeOgg("vorbis", 44100, 88200))
	if err != nil || v.Codec != "vorbis" || v.Rate != 44100 || v.Seconds != 2 {
		t.Fatalf("vorbis: %+v %v", v, err)
	}
	o, err := parseOgg(fakeOgg("opus", 0, 48000+312))
	if err != nil || o.Codec != "opus" || o.Seconds != 1 {
		t.Fatalf("opus: %+v %v", o, err)
	}
	if _, err := parseOgg([]byte("RIFF....WAVE")); err == nil {
		t.Fatal("a WAV must not pass as Ogg")
	}
}

const audioSources = `licenses:
  ok-model: {commercial: true}
files:
  babble/: {model: m, workflow: babble, seed: 1, license: ok-model}
  audio/: {model: m, workflow: sfx, seed: 2, license: ok-model}
`

func TestBabbleAndWorldAudio(t *testing.T) {
	cfg := testConfig(t)
	root := filepath.Join(t.TempDir(), "guides")
	if err := os.MkdirAll(root, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(root, "SOURCES.yaml"), []byte(audioSources), 0o644); err != nil {
		t.Fatal(err)
	}
	for i := 1; i <= cfg.Audio.Syllables; i++ {
		writeOgg(t, filepath.Join(root, "babble", "maly", fmt.Sprintf("%02d.ogg", i)), 0.2)
	}
	writeOgg(t, filepath.Join(root, "babble", "robot", "01.ogg"), 0.2)
	writeOgg(t, filepath.Join(root, "babble", "kocka", "01.ogg"), 0.2)
	writeOgg(t, filepath.Join(root, "audio", "place.ogg"), 0.3)
	writeOgg(t, filepath.Join(root, "audio", "win.ogg"), 9)
	cast := &Cast{World: "guides"}
	d, err := Scan(root, "guides")
	if err != nil {
		t.Fatal(err)
	}
	rep := QA(cfg, d, cast)
	got := map[string]bool{}
	for _, f := range rep.Findings {
		if f.Level == "error" {
			got[f.Check+" "+f.Path] = true
		}
	}
	for _, want := range []string{"babble babble/robot", "babble babble/kocka", "audio audio/win.ogg"} {
		if !got[want] {
			t.Errorf("missing error %q in %v", want, got)
		}
	}
	if got["babble babble/maly"] || got["audio audio/place.ogg"] {
		t.Errorf("good files reported: %v", got)
	}

	// Without the bad files the pack carries babble/<voice>/ and lists it in world.json.
	for _, bad := range []string{"babble/robot", "babble/kocka", "audio/win.ogg"} {
		if err := os.RemoveAll(filepath.Join(root, bad)); err != nil {
			t.Fatal(err)
		}
	}
	d, _ = Scan(root, "guides")
	rep = QA(cfg, d, cast)
	if !rep.OK {
		t.Fatalf("clean delivery failed QA: %+v", rep.Findings)
	}
	out := t.TempDir()
	if _, err := Pack(cfg, d, cast, rep, PackOptions{Version: 1, Out: out, Format: "png"}); err != nil {
		t.Fatal(err)
	}
	raw, err := os.ReadFile(filepath.Join(out, "pack-guides-1-1x", "world.json"))
	if err != nil {
		t.Fatal(err)
	}
	var w worldJSON
	if err := json.Unmarshal(raw, &w); err != nil {
		t.Fatal(err)
	}
	if w.Babble["maly"] != cfg.Audio.Syllables || w.Slots["audio.place"] != "audio/place.ogg" {
		t.Fatalf("world.json: babble %v, slots %v", w.Babble, w.Slots)
	}
	if _, err := os.Stat(filepath.Join(out, "pack-guides-1-2x", "babble", "maly", "12.ogg")); err != nil {
		t.Fatal(err)
	}
}

func TestGuideKeys(t *testing.T) {
	keys, err := GuideKeys(filepath.Join("..", "..", "..", ".."))
	if err != nil {
		t.Fatal(err)
	}
	all := strings.Join(keys, " ")
	for _, k := range []string{"ovecky_t1", "guide_capture", "hintCapture", "hintGeneric", "tutorialDone",
		"guide_zajic_rolled_special_1", "guide_bobr_missed_6", "ovecky_comment_won_a_1"} {
		if !strings.Contains(" "+all+" ", " "+k+" ") {
			t.Errorf("%s missing from %v", k, keys)
		}
	}
}

func TestVoice(t *testing.T) {
	cfg := testConfig(t)
	root := filepath.Join(t.TempDir(), "voice", "cs")
	src := "licenses:\n  tts: {commercial: true}\nfiles:\n  ./: {model: tts, workflow: tts, seed: 1, license: tts}\n"
	if err := os.MkdirAll(root, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(root, "SOURCES.yaml"), []byte(src), 0o644); err != nil {
		t.Fatal(err)
	}
	writeOgg(t, filepath.Join(root, "ovecky_t1.ogg"), 2.5)
	writeOgg(t, filepath.Join(root, "hintCapture.ogg"), 1.5)
	writeOgg(t, filepath.Join(root, "nonsense.ogg"), 1)
	keys := map[string]bool{"ovecky_t1": true, "hintCapture": true, "tutorialDone": true}
	guide := []string{"hintCapture", "ovecky_t1", "tutorialDone"}
	d, err := ScanVoice(root, "cs")
	if err != nil {
		t.Fatal(err)
	}
	rep := QAVoice(cfg, d, keys, guide)
	if rep.OK || rep.Errors != 1 || !strings.Contains(rep.Findings[0].Msg+rep.Findings[1].Msg, "nonsense") {
		t.Fatalf("want one error for nonsense.ogg: %+v", rep.Findings)
	}
	if rep.Warnings != 1 {
		t.Fatalf("want one warning for the missing tutorialDone: %+v", rep.Findings)
	}
	if _, err := PackVoice(cfg, d, rep, 1, t.TempDir()); err == nil {
		t.Fatal("a failed QA must not pack")
	}

	if err := os.Remove(filepath.Join(root, "nonsense.ogg")); err != nil {
		t.Fatal(err)
	}
	d, _ = ScanVoice(root, "cs")
	rep = QAVoice(cfg, d, keys, guide)
	out := t.TempDir()
	res, err := PackVoice(cfg, d, rep, 2, out)
	if err != nil {
		t.Fatal(err)
	}
	if res.Name != "pack-voice-cs-2" || res.Sha256 == "" {
		t.Fatalf("result %+v", res)
	}
	raw, err := os.ReadFile(filepath.Join(out, "pack-voice-cs-2", "voice.json"))
	if err != nil {
		t.Fatal(err)
	}
	var v voiceJSON
	if err := json.Unmarshal(raw, &v); err != nil {
		t.Fatal(err)
	}
	if v.Lang != "cs" || v.Lines["ovecky_t1"] != "lines/ovecky_t1.ogg" || len(v.Lines) != 2 {
		t.Fatalf("voice.json %+v", v)
	}
}
