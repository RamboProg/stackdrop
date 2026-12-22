import type { Theme } from "../game/palette.ts";
import type { TowerDrop } from "../tower/sim.ts";
import type { Word } from "../ui/Caption.tsx";
import { PUNCH, RED } from "../ui/colors.ts";
import type { ClipSpec, Cue } from "./clip.ts";

/**
 * The repeatable post formats. Each returns a ClipSpec, so a post only names its theme, seed and
 * words. Scripts here are the ones the tests check: they must reach the events their captions use.
 */

export const punch = (text: string): Word => ({ text, color: PUNCH });
export const red = (text: string): Word => ({ text, color: RED });

const hookCue = (lines: Word[][], seconds = 1.6): Cue => ({
  from: { on: "start" }, to: { on: "start", after: seconds }, lines, place: "top", size: 92,
});

/** Landing offsets for a tower that drifted one way; [side] 1 is right, -1 left. */
const drifted = (side: 1 | -1, floors: number): number[] =>
  Array.from({ length: floors }, (_, i) => (i === 0 ? 0 : side * (i % 2 === 0 ? 0.25 : 0.3)));

const wobbly = (floors: number, seed: number): number[] =>
  Array.from({ length: floors }, (_, i) => (i === 0 ? 0 : ([0.15, -0.1, 0.1, -0.05, 0.12, -0.12][(i + seed) % 6])));

type Base = { id: string; theme: Theme; seed: number; hook: Word[][]; headline: string; tagline?: string };

/**
 * Perfect streaks on a leaning tower: five free floors and the tower snapping straight, once or
 * twice, then a pull-back with the floor count.
 */
export function streak(o: Base & {
  streaks?: 1 | 2;
  side?: 1 | -1;
  floors?: number;
  /** Captions while the free floors fall, one per streak. */
  pops?: Word[][][];
  balanced?: Word[][];
  outro?: Word[][];
  /** The first drop lets the landing spot swing past this many times. */
  wait?: number;
}): ClipSpec {
  const streaks = o.streaks ?? 2;
  const drops: TowerDrop[] = Array<TowerDrop>(streaks === 2 ? 8 : 3).fill(0);
  if (o.wait !== undefined) drops[0] = { offset: 0, swings: o.wait };
  // Varies with the seed so posts don't all end on the same floor count.
  const floors = o.floors ?? 6 + (o.seed % 5);
  const pops = o.pops ?? [[[punch("+5 FREE FLOORS!")]], [[punch("AGAIN!!")]]];
  const cues: Cue[] = [hookCue(o.hook)];
  for (let i = 0; i < streaks; i++) {
    cues.push({ from: { on: "streak", nth: i }, to: { on: "streakDone", nth: i }, lines: pops[i % pops.length], wobble: 3 });
    cues.push({ from: { on: "streakDone", nth: i }, seconds: 1, lines: o.balanced ?? [["TOWER"], [punch("STRAIGHTENED")]], size: 110, wobble: 3 });
  }
  cues.push({ from: { on: "showcase" }, to: { on: "end" }, lines: o.outro ?? [[punch("{score}"), "FLOORS"], ["AND COUNTING"]], place: "top" });
  return {
    id: o.id, theme: o.theme, seed: o.seed, drops,
    startFloors: floors, startOffsets: drifted(o.side ?? 1, floors), startCombo: 2,
    cues, ending: { kind: "showcase", at: { on: "streakDone", nth: -1 } },
    endCard: { headline: o.headline, tagline: o.tagline },
  };
}

/** Drops creeping to one side until the tower tips over in slow motion. */
export function collapse(o: Base & {
  side?: 1 | -1;
  /** Clean drops before the creep starts, so the run builds up first. */
  warmup?: number;
  floors?: number;
  warn?: Word[][];
  crash?: Word[][];
  after?: Word[][];
}): ClipSpec {
  const side = o.side ?? 1;
  const creep = [0.6, 0.9, 1.1, 1.3].map((x) => x * side);
  const drops: TowerDrop[] = [...Array<number>(o.warmup ?? 1).fill(0), ...creep];
  return {
    id: o.id, theme: o.theme, seed: o.seed, drops,
    startFloors: o.floors ?? 7, startOffsets: [0, 0.1, -0.1, 0.05, 0, 0.1, -0.05],
    cues: [
      hookCue(o.hook),
      { from: { on: "warn" }, to: { on: "collapse" }, lines: o.warn ?? [["IT'S", punch("LEANING...")]], wobble: 3 },
      { from: { on: "collapse" }, to: { on: "end", after: -1.3 }, lines: o.crash ?? [[red("NOOO!")]], size: 150, wobble: 4 },
      { from: { on: "end", after: -1.3 }, to: { on: "end" }, lines: o.after ?? [["ONE BAD DROP..."]], size: 92 },
    ],
    ending: { kind: "collapse" },
    endCard: { headline: o.headline, tagline: o.tagline },
  };
}

/** A tower pushed to the edge ("LEANING"), then saved by five perfects that straighten it. */
export function rescue(o: Base & {
  side?: 1 | -1;
  warn?: Word[][];
  pop?: Word[][];
  saved?: Word[][];
  outro?: Word[][];
}): ClipSpec {
  const side = o.side ?? 1;
  const drops: TowerDrop[] = [0.9 * side, 1.0 * side, 0, 0, 0, 0, 0];
  return {
    id: o.id, theme: o.theme, seed: o.seed, drops,
    startFloors: 7, startOffsets: wobbly(7, o.seed),
    cues: [
      hookCue(o.hook),
      { from: { on: "warn" }, seconds: 1.3, lines: o.warn ?? [[red("LEANING!")]], size: 120, wobble: 4 },
      { from: { on: "streak" }, to: { on: "streakDone" }, lines: o.pop ?? [[punch("5 PERFECTS...")]], wobble: 3 },
      { from: { on: "streakDone" }, seconds: 1.1, lines: o.saved ?? [[punch("SAVED!")]], size: 140, wobble: 4 },
      { from: { on: "showcase" }, to: { on: "end" }, lines: o.outro ?? [["CLUTCH."]], place: "top" },
    ],
    ending: { kind: "showcase", at: { on: "streakDone" } },
    endCard: { headline: o.headline, tagline: o.tagline },
  };
}

/**
 * Lives on the line: modules slip off and cost hearts. [survive] ends on a streak that saves the
 * run; otherwise the third slip ends it.
 */
export function slips(o: Base & {
  survive: boolean;
  first?: Word[][];
  second?: Word[][];
  finale?: Word[][];
}): ClipSpec {
  const cues: Cue[] = [
    hookCue(o.hook),
    { from: { on: "slip", nth: 0 }, seconds: 1.1, lines: o.first ?? [[red("SLIPPED!")]], size: 120, wobble: 4 },
    { from: { on: "slip", nth: 1 }, seconds: 1.3, lines: o.second ?? [["LAST", red("LIFE...")]], size: 120, wobble: 4 },
  ];
  if (o.survive) {
    cues.push({ from: { on: "streakDone" }, seconds: 1.2, lines: o.finale ?? [[punch("STILL ALIVE!")]], size: 130, wobble: 4 });
    return {
      id: o.id, theme: o.theme, seed: o.seed,
      drops: [0, 2.2, 0, -2.25, 0, 0, 0, 0, 0],
      startFloors: 9, startOffsets: wobbly(9, o.seed),
      cues, ending: { kind: "showcase", at: { on: "streakDone" }, hold: 1.2 },
      endCard: { headline: o.headline, tagline: o.tagline },
    };
  }
  cues.push({ from: { on: "slip", nth: 2 }, to: { on: "end" }, lines: o.finale ?? [[red("GAME OVER")]], size: 130, wobble: 4 });
  return {
    id: o.id, theme: o.theme, seed: o.seed,
    drops: [0, 2.2, 0, 0, -2.25, 0.4, 2.3],
    startFloors: 9, startOffsets: wobbly(9, o.seed),
    cues, ending: { kind: "cut", at: { on: "slip", nth: 2, after: 2 } },
    endCard: { headline: o.headline, tagline: o.tagline },
  };
}

/** A tall run that keeps going for a few clean drops, then pulls back over the whole tower. */
export function tall(o: Base & { floors: number; drops?: TowerDrop[]; outro: Word[][] }): ClipSpec {
  const drops = o.drops ?? [0, 0.3, 0, -0.25, 0];
  return {
    id: o.id, theme: o.theme, seed: o.seed, drops,
    startFloors: o.floors, startOffsets: wobbly(o.floors, o.seed),
    cues: [
      hookCue(o.hook),
      { from: { on: "showcase" }, to: { on: "end" }, lines: o.outro, place: "top" },
    ],
    ending: { kind: "showcase", at: { on: "release", nth: -1, after: 0.6 }, hold: 2 },
    endCard: { headline: o.headline, tagline: o.tagline },
  };
}
