import { Audio } from "@remotion/media";
import { AbsoluteFill, interpolate, Sequence, staticFile, useCurrentFrame } from "remotion";
import { THEMES, type Family, type Theme } from "../game/palette.ts";
import { FORMAT, hex, sec } from "../lib/format.ts";
import { simulateTower, type TowerResult } from "../tower/sim.ts";
import { TowerScene } from "../tower/TowerScene.tsx";
import { TowerSfx } from "../tower/TowerSfx.tsx";
import { Caption, type Word } from "../ui/Caption.tsx";
import { PUNCH } from "../ui/colors.ts";
import { EndCard } from "../ui/EndCard.tsx";
import { MusicBed } from "../ui/MusicBed.tsx";
import { gameplayTaps, TapDots, type Tap } from "../ui/TapDots.tsx";
import { rowCenter, themesLayout } from "../ui/themesScreen.ts";
import { ThemesLayer } from "../ui/ThemesLayer.tsx";

/**
 * "Pick your vibe" ads: the Themes screen as in the game. Each tap restyles the screen and
 * cross-fades the tower behind it to the new theme, then the list closes on a short run in that
 * theme. A ThemesSpec picks the themes, the hook and the end card, so several posts share this.
 */

const GEMS = 1240;
/** Before the row tap: list open (plus a tab tap when the tab changes). */
const TAB_TAP = sec(0.3);
const ROW_TAP = sec(0.4);
const FADE = sec(0.5);
const LIST_CLOSE = sec(0.35);
const CLOSE_TIME = sec(0.15);
/** When the run's first perfect drop lands, counted from the list closing. */
const PERFECT_IN = sec(0.75);

export type Shot = { theme: Theme; family: Family };
export type ThemesSpec = {
  id: string;
  hookTheme: Theme;
  hookLines: Word[][];
  shots: Shot[];
  /** Seconds of gameplay per theme (default 1.7). */
  play?: number;
  /** Seconds of the opening shot (default 1.4). */
  hook?: number;
  /** Seed offset so different posts get different towers. */
  seed?: number;
  headline: string;
};

type Segment = Shot & {
  sim: TowerResult;
  /** Sim frame shown at the segment's first frame. */
  startAt: number;
  from: number;
  tabTap: number | null;
  rowTap: number;
  close: number;
  length: number;
};

type BuiltThemes = {
  spec: ThemesSpec;
  hookSim: TowerResult;
  hookStart: number;
  hookEnd: number;
  segments: Segment[];
  end: number;
  duration: number;
  taps: Tap[];
};

function run(theme: Theme, seed: number): TowerResult {
  return simulateTower({
    theme,
    ...FORMAT,
    frames: sec(14),
    drops: [{ offset: 0, swings: 1 }, 0, 0, 0],
    startFloors: 6 + (seed % 7),
    startOffsets: [0, 0.15, -0.1, 0.1, -0.05, 0.1],
    seed,
  });
}

const firstPerfect = (sim: TowerResult, id: string): number => {
  const f = sim.events.find((e) => e.kind === "perfect")?.frame;
  if (f === undefined) throw new Error(`${id}: a run never lands a perfect drop`);
  return f;
};

const layout = themesLayout(FORMAT.width, FORMAT.height);
const tabCenter = (family: Family): { x: number; y: number } => {
  const r = layout.tabs[family === "calm" ? 0 : 1];
  return { x: (r.left + r.right) / 2, y: (r.top + r.bottom) / 2 };
};

const cache = new Map<string, BuiltThemes>();

export function buildThemes(spec: ThemesSpec): BuiltThemes {
  const hit = cache.get(spec.id);
  if (hit !== undefined) return hit;
  const seed = spec.seed ?? 0;
  const hookEnd = sec(spec.hook ?? 1.4);
  const play = sec(spec.play ?? 1.7);
  const hookSim = run(spec.hookTheme, 1 + seed);
  const hookStart = Math.max(0, firstPerfect(hookSim, spec.id) - sec(0.7));

  const segments: Segment[] = [];
  let from = hookEnd;
  let family: Family = "calm";
  spec.shots.forEach((shot, i) => {
    const tabTap = shot.family !== family ? TAB_TAP : null;
    const rowTap = (tabTap ?? 0) + ROW_TAP;
    const close = rowTap + FADE + LIST_CLOSE;
    const length = close + play;
    const sim = run(shot.theme, i + 2 + seed);
    const startAt = firstPerfect(sim, spec.id) - (close + PERFECT_IN);
    if (startAt < 0) throw new Error(`${spec.id} ${shot.theme.name}: the first perfect drop comes too early for the list`);
    segments.push({ ...shot, sim, startAt, from, tabTap, rowTap, close, length });
    from += length;
    family = shot.family;
  });

  const taps: Tap[] = [
    ...gameplayTaps(hookSim.events.filter((e) => e.kind === "release").map((e) => e.frame), hookStart).filter((t) => t.frame < hookEnd),
    ...segments.flatMap((s) => [
      ...(s.tabTap === null ? [] : [{ frame: s.from + s.tabTap, ...tabCenter(s.family) }]),
      { frame: s.from + s.rowTap, ...rowCenter(layout, s.family, s.theme.id, FORMAT.width) },
      ...gameplayTaps(s.sim.events.filter((e) => e.kind === "release").map((e) => e.frame), s.startAt - s.from)
        .filter((t) => t.frame >= s.from + s.close && t.frame < s.from + s.length),
    ]),
  ];
  const built = { spec, hookSim, hookStart, hookEnd, segments, end: from, duration: from + sec(2.6), taps };
  cache.set(spec.id, built);
  return built;
}

type Prev = { theme: Theme; sim: TowerResult; startAt: number };

const ThemeShot: React.FC<{ seg: Segment; prev: Prev }> = ({ seg, prev }) => {
  const frame = useCurrentFrame();
  const fade = interpolate(frame, [seg.rowTap, seg.rowTap + FADE], [1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const listAlpha = interpolate(frame, [seg.close - CLOSE_TIME, seg.close], [1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const family: Family = seg.tabTap !== null && frame < seg.tabTap ? (seg.family === "calm" ? "neon" : "calm") : seg.family;
  const selected = frame >= seg.rowTap;
  const onScreen = selected ? seg.theme : prev.theme;
  return (
    <AbsoluteFill>
      <TowerScene sim={seg.sim} theme={seg.theme} hud={frame >= seg.close} startAt={seg.startAt} gems={GEMS} />
      {fade > 0 && (
        <AbsoluteFill style={{ opacity: fade }}>
          <TowerScene sim={prev.sim} theme={prev.theme} hud={false} startAt={prev.startAt} gems={GEMS} />
        </AbsoluteFill>
      )}
      <ThemesLayer theme={onScreen} family={family} inUse={onScreen.id} gems={GEMS} alpha={listAlpha} />
      {seg.tabTap !== null && (
        <Sequence from={seg.tabTap} durationInFrames={sec(0.3)} layout="none">
          <Audio src={staticFile("sfx/button.wav")} volume={0.8} />
        </Sequence>
      )}
      <Sequence from={seg.rowTap} durationInFrames={sec(0.3)} layout="none">
        <Audio src={staticFile("sfx/button.wav")} volume={0.8} />
      </Sequence>
      <Sequence from={seg.close} layout="none">
        <TowerSfx sim={seg.sim} startAt={seg.startAt + seg.close} />
      </Sequence>
      <Sequence from={seg.close + sec(0.1)}>
        <Caption y={1420} size={120} wobble={2} lines={[[{ text: seg.theme.name.toUpperCase(), color: hex(seg.theme.accent) }]]} />
      </Sequence>
    </AbsoluteFill>
  );
};

export const ThemesClip: React.FC<{ spec: ThemesSpec }> = ({ spec }) => {
  const { hookSim, hookStart, hookEnd, segments, end, taps } = buildThemes(spec);
  return (
    <AbsoluteFill style={{ background: "black" }}>
      <Sequence durationInFrames={hookEnd}>
        <TowerScene sim={hookSim} theme={spec.hookTheme} hud={false} startAt={hookStart} gems={GEMS} />
        <TowerSfx sim={hookSim} startAt={hookStart} />
        <Caption y={215} size={104} lines={spec.hookLines} />
      </Sequence>
      {segments.map((seg, i) => {
        const prev: Prev = i === 0
          ? { theme: spec.hookTheme, sim: hookSim, startAt: hookStart + hookEnd }
          : { theme: segments[i - 1].theme, sim: segments[i - 1].sim, startAt: segments[i - 1].startAt + segments[i - 1].length };
        return (
          <Sequence key={seg.theme.id} from={seg.from} durationInFrames={seg.length}>
            <ThemeShot seg={seg} prev={prev} />
          </Sequence>
        );
      })}
      <TapDots taps={taps} />
      <Sequence from={end}>
        <EndCard accent={hex(spec.hookTheme.accent)} accent2={hex(spec.hookTheme.accent2)} headline={spec.headline} tagline="Swing. Drop. Stay balanced." />
      </Sequence>
      <MusicBed />
    </AbsoluteFill>
  );
};

/** The original "Pick your vibe" ad. */
const ORIGINAL: ThemesSpec = {
  id: "TowerThemes",
  hookTheme: THEMES.synthwave,
  hookLines: [["PICK YOUR"], [{ text: "VIBE", color: PUNCH }]],
  shots: [
    { theme: THEMES.sakura, family: "calm" },
    { theme: THEMES.aurora, family: "calm" },
    { theme: THEMES.toxic, family: "neon" },
    { theme: THEMES.ice, family: "neon" },
  ],
  headline: "14 themes. Which one is you?",
};

export const TOWER_THEMES_DURATION = buildThemes(ORIGINAL).duration;
export const TowerThemes: React.FC = () => <ThemesClip spec={ORIGINAL} />;
