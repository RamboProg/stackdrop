import { Composition, Folder, Still } from "remotion";
import { TOWER_COLLAPSE_DURATION, TowerCollapse } from "./ads/TowerCollapse.tsx";
import { TOWER_STREAK_DURATION, TowerStreak } from "./ads/TowerStreak.tsx";
import { buildThemes, ThemesClip, TOWER_THEMES_DURATION, TowerThemes } from "./ads/TowerThemes.tsx";
import { GrabStacksLogo, GrabStacksMark } from "./brand/GrabStacksLogo.tsx";
import { buildClip } from "./clips/clip.ts";
import { POSTS } from "./clips/month.ts";
import { TowerClip } from "./clips/TowerClip.tsx";
import { FORMAT } from "./lib/format.ts";

/** Durations come from simulating each post, done only when that post is opened or rendered. */
const towerPosts = POSTS.flatMap((p) => (p.video.kind === "tower" ? [p.video.spec] : []));
const themesPosts = POSTS.flatMap((p) => (p.video.kind === "themes" ? [p.video.spec] : []));

export const Root: React.FC = () => (
  <>
    <Composition id="TowerStreak" component={TowerStreak} durationInFrames={TOWER_STREAK_DURATION} {...FORMAT} />
    <Composition id="TowerCollapse" component={TowerCollapse} durationInFrames={TOWER_COLLAPSE_DURATION} {...FORMAT} />
    <Composition id="TowerThemes" component={TowerThemes} durationInFrames={TOWER_THEMES_DURATION} {...FORMAT} />
    <Folder name="Month">
      {towerPosts.map((spec) => (
        <Composition
          key={spec.id}
          id={spec.id}
          component={TowerClip}
          defaultProps={{ spec }}
          calculateMetadata={({ props }) => ({ durationInFrames: buildClip(props.spec).duration })}
          durationInFrames={1}
          {...FORMAT}
        />
      ))}
      {themesPosts.map((spec) => (
        <Composition
          key={spec.id}
          id={spec.id}
          component={ThemesClip}
          defaultProps={{ spec }}
          calculateMetadata={({ props }) => ({ durationInFrames: buildThemes(props.spec).duration })}
          durationInFrames={1}
          {...FORMAT}
        />
      ))}
    </Folder>
    <Folder name="Brand">
      <Still id="GrabStacksLogo" component={GrabStacksLogo} width={1600} height={1600} defaultProps={{ background: true }} />
      <Still id="GrabStacksMark" component={GrabStacksMark} width={1024} height={1024} defaultProps={{ background: true }} />
    </Folder>
  </>
);
