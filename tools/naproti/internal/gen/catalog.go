package gen

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"gopkg.in/yaml.v3"
)

// Catalog is content/games/catalog.yaml (NAPROTI_PLAN 5.1, 5.2).
type Catalog struct {
	Engines []struct {
		ID    string `yaml:"id"`
		Guide string `yaml:"guide"`
	} `yaml:"engines"`
	Guides []string `yaml:"guides"`
	Worlds []string `yaml:"worlds"`
	// FreeWorlds are playable without the purchase (specs/meta.md, Odemčení).
	FreeWorlds []string `yaml:"free_worlds"`
	Games      []Game   `yaml:"games"`
}

// Game is one row of the catalog.
type Game struct {
	ID      string   `yaml:"id"`
	Engine  string   `yaml:"engine"`
	Turns   string   `yaml:"turns"` // T | TF | S | R
	Hidden  []string `yaml:"hidden"`
	Source  string   `yaml:"source"` // gtt | new
	MinAge  int      `yaml:"min_age"`
	Minutes int      `yaml:"minutes"`
	Free    bool     `yaml:"free"`
}

var turnModels = map[string]string{"T": "turns", "TF": "turns", "S": "simultaneous", "R": "realtime"}

var hiddenKinds = map[string]bool{"peek": true, "blind": true, "open": true}

// LoadCatalog reads and checks the catalog.
func LoadCatalog(root, path string) (*Catalog, error) {
	b, err := os.ReadFile(filepath.Join(root, path))
	if err != nil {
		return nil, err
	}
	var c Catalog
	if err := yaml.Unmarshal(b, &c); err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	guides := map[string]bool{}
	for _, g := range c.Guides {
		guides[g] = true
	}
	engines := map[string]bool{}
	for _, e := range c.Engines {
		if !guides[e.Guide] {
			return nil, fmt.Errorf("%s: engine %s has unknown guide %s", path, e.ID, e.Guide)
		}
		engines[e.ID] = true
	}
	seen := map[string]bool{}
	for _, g := range c.Games {
		switch {
		case seen[g.ID]:
			return nil, fmt.Errorf("%s: duplicate game %s", path, g.ID)
		case !engines[g.Engine]:
			return nil, fmt.Errorf("%s: game %s uses unknown engine %s", path, g.ID, g.Engine)
		case turnModels[g.Turns] == "":
			return nil, fmt.Errorf("%s: game %s has turns %q (T, TF, S, R)", path, g.ID, g.Turns)
		case g.Source != "gtt" && g.Source != "new":
			return nil, fmt.Errorf("%s: game %s has source %q (gtt, new)", path, g.ID, g.Source)
		case g.MinAge < 3 || g.Minutes < 1:
			return nil, fmt.Errorf("%s: game %s needs min_age and minutes", path, g.ID)
		}
		for _, h := range g.Hidden {
			if !hiddenKinds[h] {
				return nil, fmt.Errorf("%s: game %s has hidden %q (peek, blind, open)", path, g.ID, h)
			}
		}
		seen[g.ID] = true
	}
	worlds := map[string]bool{}
	for _, w := range c.Worlds {
		worlds[w] = true
	}
	for _, w := range c.FreeWorlds {
		if !worlds[w] {
			return nil, fmt.Errorf("%s: free_worlds has unknown world %s", path, w)
		}
	}
	return &c, nil
}

// Ids generates the GameId, EngineId, GuideId and WorldId enums and the game catalog.
func Ids(o *Output, catalog string) error {
	c, err := LoadCatalog(o.Root, catalog)
	if err != nil {
		return err
	}
	var d strings.Builder
	d.WriteString(Header("//", catalog))
	enum := func(name, doc string, vals []string) {
		fmt.Fprintf(&d, "\n%senum %s {\n", Doc("", doc), name)
		for _, v := range vals {
			fmt.Fprintf(&d, "  %s('%s'),\n", Field(v), v)
		}
		fmt.Fprintf(&d, "  ;\n\n  const %s(this.id);\n\n  /// The id as written in content files.\n  final String id;\n\n", name)
		fmt.Fprintf(&d, "  static %s? byId(String id) {\n    for (final v in values) {\n      if (v.id == id) return v;\n    }\n    return null;\n  }\n}\n", name)
	}
	var engines, games []string
	for _, e := range c.Engines {
		engines = append(engines, e.ID)
	}
	for _, g := range c.Games {
		games = append(games, g.ID)
	}
	enum("GuideId", "Animal guides, one per category (NAPROTI_PLAN 5.1).", c.Guides)
	enum("EngineId", "Game engines (NAPROTI_PLAN 5.1).", engines)
	enum("WorldId", "Worlds in the default order (NAPROTI_PLAN 9.1).", c.Worlds)
	enum("GameId", "Games in content/games/catalog.yaml, in shelf order.", games)

	d.WriteString(`
/// How the seats take turns: T and TF are turns, S simultaneous, R realtime (NAPROTI_PLAN 5.2).
enum TurnKind { t, tf, s, r }

/// Catalog row of one game.
class GameMeta {
  const GameMeta({
    required this.id,
    required this.engine,
    required this.turns,
    required this.hidden,
    required this.fromGtt,
    required this.minAge,
    required this.minutes,
    this.free = false,
  });

  final GameId id;
  final EngineId engine;
  final TurnKind turns;

  /// Hidden-information techniques: peek, blind, open (NAPROTI_PLAN 4.4).
  final List<String> hidden;

  /// Rules vendored from GTT (NAPROTI_PLAN 6.3).
  final bool fromGtt;
  final int minAge;

  /// Target length of one game.
  final int minutes;

  /// Playable without the purchase (specs/meta.md, Odemčení).
  final bool free;

  /// The table tilts towards the seat to move (NAPROTI_PLAN 4.8).
  bool get tilts => turns == TurnKind.t || turns == TurnKind.tf;
}

/// Guide of each engine.
const Map<EngineId, GuideId> engineGuide = {
`)
	for _, e := range c.Engines {
		fmt.Fprintf(&d, "  EngineId.%s: GuideId.%s,\n", Field(e.ID), Field(e.Guide))
	}
	d.WriteString("};\n\n/// Every game of content/games/catalog.yaml.\nconst Map<GameId, GameMeta> gameCatalog = {\n")
	for _, g := range c.Games {
		h := make([]string, len(g.Hidden))
		for i, x := range g.Hidden {
			h[i] = "'" + x + "'"
		}
		free := ""
		if g.Free {
			free = ", free: true"
		}
		fmt.Fprintf(&d, "  GameId.%s: GameMeta(id: GameId.%s, engine: EngineId.%s, turns: TurnKind.%s, hidden: [%s], fromGtt: %t, minAge: %d, minutes: %d%s),\n",
			Field(g.ID), Field(g.ID), Field(g.Engine), strings.ToLower(g.Turns), strings.Join(h, ", "), g.Source == "gtt", g.MinAge, g.Minutes, free)
	}
	d.WriteString("};\n\n/// Worlds playable without the purchase (specs/meta.md, Odemčení).\nconst Set<WorldId> freeWorlds = {")
	for i, w := range c.FreeWorlds {
		if i > 0 {
			d.WriteString(", ")
		}
		fmt.Fprintf(&d, "WorldId.%s", Field(w))
	}
	d.WriteString("};\n")
	o.Add("packages/shared_gen/lib/src/ids.g.dart", []byte(d.String()))
	return nil
}
