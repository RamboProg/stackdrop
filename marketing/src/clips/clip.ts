import type { Theme } from "../game/palette.ts";
import { FORMAT, sec } from "../lib/format.ts";
import { simulateTower, type TowerConfig, type TowerDrop, type TowerEventKind, type TowerResult } from "../tower/sim.ts";
import type { Word } from "../ui/Caption.tsx";

/**
 * A tower clip described as data: a scripted run, captions tied to game events, and how it ends.
 * One generic composition (TowerClip) plays any of them, so a month of posts is a list of specs.
 */

/**
 * A moment in the run. `on` is a game event (the nth one, 0-based; negative counts from the end),
 * "streak" (a perfect that starts five free floors), "start", "showcase" (camera pull-back) or
 * "end" (the end card). `after` shifts it by seconds.
 */
export type Anchor = { on: TowerEventKind | "streak" | "start" | "showcase" | "end"; nth?: number; after?: number };

export type Cue = {
  from: Anchor;
  /** Until this moment, or for `seconds` (default 1.2). */
  to?: Anchor;
  seconds?: number;
  lines: Word[][];
  /** "top" sits under the HUD score, "low" above the platform buttons (default). */
  place?: "top" | "low";
  size?: number;
  wobble?: number;
};

export type Ending =
  /** The crane stops `after` seconds past the anchor and the camera pulls back over the tower. */
  | { kind: "showcase"; at: Anchor; hold?: number }
  /** Slow motion while the tower tips and breaks; ends once the pieces settle. */
  | { kind: "collapse"; hold?: number }
  /** Cuts to the end card at the anchor. */
  | { kind: "cut"; at: Anchor };

export type ClipSpec = {
  id: string;
  theme: Theme;
  seed: number;
  drops: TowerDrop[];
  startFloors?: number;
  startOffsets?: number[];
  startCombo?: number;
  /** Seconds the HUD stays hidden so the hook caption reads cleanly (default 1.6). */
  hook?: number;
  cues: Cue[];
  ending: Ending;
  endCard: { headline: string; tagline?: string };
};

export type BuiltClip = {
  spec: ClipSpec;
  sim: TowerResult;
  /** First frame of the end card. */
  end: number;
  duration: number;
  showcase: number | null;
  frameOf: (anchor: Anchor) => number;
};

export const END_CARD = sec(2.6);
const SIM_SECONDS = 26;

const cache = new Map<string, BuiltClip>();

/** Simulates a spec once per bundle; the composition and its metadata share the result. */
export function buildClip(spec: ClipSpec): BuiltClip {
  const hit = cache.get(spec.id);
  if (hit !== undefined) return hit;
  const built = build(spec);
  cache.set(spec.id, built);
  return built;
}

function build(spec: ClipSpec): BuiltClip {
  const base: TowerConfig = {
    theme: spec.theme,
    ...FORMAT,
    frames: sec(SIM_SECONDS),
    drops: spec.drops,
    seed: spec.seed,
    startFloors: spec.startFloors,
    startOffsets: spec.startOffsets,
    startCombo: spec.startCombo,
  };
  const first = simulateTower(base);
  const { ending } = spec;

  if (ending.kind === "showcase") {
    const showcaseAt = eventTime(spec, first, ending.at) + 0.9;
    const sim = simulateTower({ ...base, showcaseAt });
    const showcase = sim.frames.findIndex((f) => f.time >= showcaseAt && f.hook === "empty" && !f.streakActive);
    if (showcase < 0) throw new Error(`${spec.id}: the crane never stops for the showcase`);
    return finish(spec, sim, showcase + sec(ending.hold ?? 1.2), showcase);
  }
  if (ending.kind === "collapse") {
    const collapseTime = first.events.find((e) => e.kind === "collapse")?.time;
    if (collapseTime === undefined) throw new Error(`${spec.id}: the script never collapses`);
    const slowFrom = collapseTime - 0.15;
    const slowTo = collapseTime + 1.35;
    const sim = simulateTower({ ...base, timeScale: (t) => (t >= slowFrom && t <= slowTo ? 0.35 : 1) });
    const settle = sim.frames.findIndex((f) => f.time >= slowTo);
    if (settle < 0) throw new Error(`${spec.id}: the collapse does not settle inside the simulation`);
    return finish(spec, sim, settle + sec(ending.hold ?? 1.3), null);
  }
  const partial = finish(spec, first, 0, null);
  return finish(spec, first, partial.frameOf(ending.at), null);
}

function finish(spec: ClipSpec, sim: TowerResult, end: number, showcase: number | null): BuiltClip {
  const frameOf = (anchor: Anchor): number => {
    const shift = sec(anchor.after ?? 0);
    switch (anchor.on) {
      case "start":
        return shift;
      case "end":
        return end + shift;
      case "showcase":
        if (showcase === null) throw new Error(`${spec.id}: "showcase" anchor without a showcase ending`);
        return showcase + shift;
      default:
        return pick(spec, sim, anchor).frame + shift;
    }
  };
  if (end > sim.frames.length) throw new Error(`${spec.id}: the clip outlasts the ${SIM_SECONDS}s simulation`);
  return { spec, sim, end, duration: end + END_CARD, showcase, frameOf };
}

function pick(spec: ClipSpec, sim: TowerResult, anchor: Anchor): { frame: number; time: number } {
  const matches = anchor.on === "streak"
    ? sim.events.filter((e) => e.kind === "perfect" && e.combo % 5 === 0)
    : sim.events.filter((e) => e.kind === anchor.on);
  const nth = anchor.nth ?? 0;
  const event = matches.at(nth);
  if (event === undefined) throw new Error(`${spec.id}: no ${anchor.on} #${nth} (the run has ${matches.length})`);
  return event;
}

function eventTime(spec: ClipSpec, sim: TowerResult, anchor: Anchor): number {
  return pick(spec, sim, anchor).time + (anchor.after ?? 0);
}

/** Final score shown at the end of a clip, for captions like "26 FLOORS". */
export function finalScore(clip: BuiltClip): number {
  return clip.sim.frames[Math.min(clip.end, clip.sim.frames.length - 1)].score;
}
