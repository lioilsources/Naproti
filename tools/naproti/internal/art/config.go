// Package art checks a delivery from the art session (specs/art-delivery.md) and turns it into
// world packs for the app (specs/pack.md).
package art

import (
	"bytes"
	"fmt"
	"os"

	"gopkg.in/yaml.v3"
)

// QAPath is the threshold file relative to the Naproti root.
const QAPath = "content/qa.yaml"

// Density is the pixel size of each asset kind in one pack density.
type Density struct {
	Figure   int    `yaml:"figure"`
	Portrait [2]int `yaml:"portrait"`
	Board    int    `yaml:"board"`
	Prop     int    `yaml:"prop"`
	Die      int    `yaml:"die"`
}

// Config mirrors content/qa.yaml.
type Config struct {
	FpsMin              int                `yaml:"fps_min"`
	PackFps             int                `yaml:"pack_fps"`
	ClipTolerance       float64            `yaml:"clip_tolerance"`
	AlphaCutoff         uint8              `yaml:"alpha_cutoff"`
	IslandMaxPx         int                `yaml:"island_max_px"`
	FootDriftMax        float64            `yaml:"foot_drift_max"`
	SeamMax             float64            `yaml:"seam_max"`
	EdgeBgMax           float64            `yaml:"edge_bg_max"`
	EdgeStrip           float64            `yaml:"edge_strip"`
	WebpQuality         int                `yaml:"webp_quality"`
	ClipSeconds         map[string]float64 `yaml:"clip_seconds"`
	PortraitClipSeconds map[string]float64 `yaml:"portrait_clip_seconds"`
	Loops               []string           `yaml:"loops"`
	Density             map[string]Density `yaml:"density"`
	AtlasMax            int                `yaml:"atlas_max"`
	BudgetMB            map[string]float64 `yaml:"budget_mb"`
}

// LoadConfig reads content/qa.yaml strictly (unknown keys are errors).
func LoadConfig(path string) (*Config, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	var c Config
	dec := yaml.NewDecoder(bytes.NewReader(raw))
	dec.KnownFields(true)
	if err := dec.Decode(&c); err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	if c.FpsMin <= 0 || c.PackFps <= 0 || c.AtlasMax <= 0 {
		return nil, fmt.Errorf("%s: fps_min, pack_fps and atlas_max must be positive", path)
	}
	for _, d := range []string{"1x", "2x"} {
		if _, ok := c.Density[d]; !ok {
			return nil, fmt.Errorf("%s: density %q missing", path, d)
		}
	}
	return &c, nil
}

func (c *Config) isLoop(clip string) bool {
	for _, l := range c.Loops {
		if l == clip {
			return true
		}
	}
	return false
}
