import { AbsoluteFill, interpolate, Sequence, useCurrentFrame } from "remotion";
import { hex, sec } from "../lib/format.ts";
import { TowerScene } from "../tower/TowerScene.tsx";
import { TowerSfx } from "../tower/TowerSfx.tsx";
import { Caption, type Word } from "../ui/Caption.tsx";
import { RED } from "../ui/colors.ts";
import { EndCard } from "../ui/EndCard.tsx";
import { MusicBed } from "../ui/MusicBed.tsx";
import { gameplayTaps, TapDots } from "../ui/TapDots.tsx";
import { buildClip, finalScore, type BuiltClip, type ClipSpec, type Cue } from "./clip.ts";

const TOP_Y = 215;
const LOW_Y = 1420;

/** "{score}" in a caption becomes the clip's final floor count. */
const fill = (lines: Word[][], score: number): Word[][] =>
  lines.map((line) =>
    line.map((w) =>
      typeof w === "string" ? w.replace("{score}", String(score)) : { ...w, text: w.text.replace("{score}", String(score)) },
    ),
  );

const CueCaption: React.FC<{ clip: BuiltClip; cue: Cue }> = ({ clip, cue }) => {
  const from = clip.frameOf(cue.from);
  const to = cue.to === undefined ? from + sec(cue.seconds ?? 1.2) : clip.frameOf(cue.to);
  const length = Math.min(to, clip.end) - from;
  if (length <= 0) return null;
  const top = cue.place === "top";
  return (
    <Sequence from={from} durationInFrames={length}>
      <Caption
        y={top ? TOP_Y : LOW_Y}
        size={cue.size ?? (top ? 96 : 104)}
        wobble={cue.wobble ?? 2}
        lines={fill(cue.lines, finalScore(clip))}
      />
    </Sequence>
  );
};

/** A red flash when the tower gives way. */
const CollapseFlash: React.FC<{ at: number }> = ({ at }) => {
  const frame = useCurrentFrame();
  const opacity = interpolate(frame, [at, at + sec(0.06), at + sec(0.3)], [0, 0.35, 0], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });
  return <AbsoluteFill style={{ background: RED, opacity }} />;
};

export const TowerClip: React.FC<{ spec: ClipSpec }> = ({ spec }) => {
  const frame = useCurrentFrame();
  const clip = buildClip(spec);
  const { sim, end, showcase } = clip;
  const hookEnd = sec(spec.hook ?? 1.6);
  const hud = frame >= hookEnd && (showcase === null || frame < showcase);
  const collapse = sim.events.find((e) => e.kind === "collapse")?.frame;
  const taps = gameplayTaps(sim.events.filter((e) => e.kind === "release" && e.frame < end).map((e) => e.frame));
  return (
    <AbsoluteFill style={{ background: "black" }}>
      <TowerScene sim={sim} theme={spec.theme} hud={hud} />
      <TapDots taps={taps} />
      {collapse !== undefined && <CollapseFlash at={collapse} />}
      {spec.cues.map((cue, i) => (
        <CueCaption key={i} clip={clip} cue={cue} />
      ))}
      <Sequence from={end}>
        <EndCard
          accent={hex(spec.theme.accent)}
          accent2={hex(spec.theme.accent2)}
          headline={spec.endCard.headline}
          tagline={spec.endCard.tagline ?? "Swing. Drop. Stay balanced."}
        />
      </Sequence>
      <Sequence durationInFrames={end} layout="none">
        <TowerSfx sim={sim} />
      </Sequence>
      <MusicBed />
    </AbsoluteFill>
  );
};
