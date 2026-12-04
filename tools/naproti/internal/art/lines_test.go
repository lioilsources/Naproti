package art

import (
	"path/filepath"
	"strings"
	"testing"
)

func TestVoiceLines(t *testing.T) {
	for _, lang := range []string{"cs", "en"} {
		lines, err := VoiceLines(filepath.Join("..", "..", "..", ".."), lang)
		if err != nil {
			t.Fatal(err)
		}
		guide := map[string]string{}
		for _, l := range lines {
			if strings.TrimSpace(l.Text) == "" {
				t.Errorf("%s %s: empty text", lang, l.Key)
			}
			guide[l.Key] = l.Guide
		}
		for k, want := range map[string]string{"ovecky_t1": "sova", "guide_zajic_rolled_special_1": "zajic",
			"ovecky_comment_won_a_1": "sova", "hintCapture": SharedGuide, "tutorialDone": SharedGuide} {
			if guide[k] != want {
				t.Errorf("%s %s: guide %q, want %q", lang, k, guide[k], want)
			}
		}
		if lines[len(lines)-1].Guide != SharedGuide || lines[0].Guide != "sova" {
			t.Errorf("%s: order sova first, shared last; got %s … %s", lang, lines[0].Guide, lines[len(lines)-1].Guide)
		}
	}
}

func TestVoiceLinesTSV(t *testing.T) {
	got := string(VoiceLinesTSV([]VoiceLine{{Key: "k", Guide: "sova", Text: "a\tb\nc"}}))
	if got != "key\tguide\ttext\nk\tsova\ta b c\n" {
		t.Errorf("got %q", got)
	}
}
