import { THEMES } from "../game/palette.ts";
import type { ThemesSpec } from "../ads/TowerThemes.tsx";
import type { Word } from "../ui/Caption.tsx";
import type { ClipSpec } from "./clip.ts";
import { collapse, punch, red, rescue, slips, streak, tall } from "./formats.ts";

/**
 * A month of posts: 40 videos over 30 days (two on every third day), mixing the formats so no two
 * posts in a row feel the same. The first three are the original ads. `pnpm month` renders the
 * rest to out/month/ and `pnpm plan` writes CONTENT_PLAN.md from this list.
 */

export type Pillar = "Streak" | "Fail" | "Themes" | "Calm" | "Rescue" | "Lives" | "Tall";

export type Video =
  | { kind: "original"; id: "TowerStreak" | "TowerCollapse" | "TowerThemes" }
  | { kind: "tower"; spec: ClipSpec }
  | { kind: "themes"; spec: ThemesSpec };

export type Post = {
  day: number;
  slot: "midday" | "evening";
  pillar: Pillar;
  video: Video;
  /** What the post says under the video (TikTok/Instagram); the first line also titles Shorts. */
  caption: string;
  title: string;
  /** A question to pin as the first comment, to start replies. */
  ask: string;
};

const calmWords = {
  pops: [[[punch("FREE FLOORS")]], [[punch("AND AGAIN")]]] as Word[][][],
  balanced: [["BALANCED"]] as Word[][],
};

export const POSTS: Post[] = [
  {
    day: 1, slot: "evening", pillar: "Streak", video: { kind: "original", id: "TowerStreak" },
    title: "5 perfect drops in a row = free floors",
    caption: "5 perfect drops in a row and the tower builds itself 🏗️",
    ask: "How many perfects in a row can you get?",
  },
  {
    day: 2, slot: "evening", pillar: "Fail", video: { kind: "original", id: "TowerCollapse" },
    title: "One bad drop and it's over",
    caption: "It was leaning... I kept going anyway 💀",
    ask: "Would you have stopped?",
  },
  {
    day: 3, slot: "midday", pillar: "Themes", video: { kind: "original", id: "TowerThemes" },
    title: "Pick your vibe: 14 themes",
    caption: "Calm or neon? 14 themes to stack in ✨",
    ask: "Which theme are you picking first?",
  },
  {
    day: 3, slot: "evening", pillar: "Calm",
    video: { kind: "tower", spec: streak({
      id: "M04-CalmSakura", theme: THEMES.sakura, seed: 4, ...calmWords,
      hook: [["SOUND ON"], [punch("LISTEN TO IT CLIMB")]], outro: [[punch("{score}"), "FLOORS"], ["OF CALM"]],
      headline: "Your daily calm.", tagline: "One tap. Cherry blossoms. Breathe.",
    }) },
    title: "Sound on: the notes climb with every perfect drop",
    caption: "Every perfect drop plays the next note 🌸🔊",
    ask: "Rate how calm this is, 1 to 10",
  },
  {
    day: 4, slot: "evening", pillar: "Rescue",
    video: { kind: "tower", spec: rescue({
      id: "M05-RescueIce", theme: THEMES.ice, seed: 5,
      hook: [["IT WAS ABOUT"], [red("TO FALL...")]], headline: "Could YOU save it?",
    }) },
    title: "It was about to fall... then 5 perfects",
    caption: "Leaning tower? Five perfects fix everything 🧊",
    ask: "Would you have panicked?",
  },
  {
    day: 5, slot: "evening", pillar: "Lives",
    video: { kind: "tower", spec: slips({
      id: "M06-LivesVapor", theme: THEMES.vapor, seed: 6, survive: true,
      hook: [["3 LIVES."], [punch("DON'T WASTE THEM")]], headline: "Clutch or crash?",
    }) },
    title: "Down to the last life",
    caption: "Two slips. One life. No pressure 😅",
    ask: "Clutch or lucky?",
  },
  {
    day: 6, slot: "midday", pillar: "Tall",
    video: { kind: "tower", spec: tall({
      id: "M07-TallSynthwave", theme: THEMES.synthwave, seed: 7, floors: 30,
      hook: [["RATE THIS TOWER"], [punch("1 TO 10")]], outro: [[punch("{score}"), "FLOORS"], ["RATE IT"]],
      headline: "Beat my tower.",
    }) },
    title: "Rate this tower 1-10",
    caption: "Be honest. Rate it 1 to 10 🌆",
    ask: "Rate it 1 to 10 👇",
  },
  {
    day: 6, slot: "evening", pillar: "Fail",
    video: { kind: "tower", spec: collapse({
      id: "M08-FailToxic", theme: THEMES.toxic, seed: 8, side: -1,
      hook: [["I GOT"], [punch("GREEDY...")]], crash: [[red("WHY?!")]], after: [["SHOULD'VE WAITED."]],
      headline: "Can YOU keep it standing?",
    }) },
    title: "I got greedy...",
    caption: "Patience is a skill. I don't have it ☢️",
    ask: "Where did it go wrong?",
  },
  {
    day: 7, slot: "evening", pillar: "Streak",
    video: { kind: "tower", spec: streak({
      id: "M09-StreakLagoon", theme: THEMES.lagoon, seed: 9, wait: 1, side: -1,
      hook: [["WAIT FOR"], [punch("THE 5TH ONE")]], headline: "Can you go 5 for 5?",
    }) },
    title: "Wait for the 5th perfect",
    caption: "The 5th perfect drop is the best part 🌊",
    ask: "Did you hear the notes climb?",
  },
  {
    day: 8, slot: "evening", pillar: "Themes",
    video: { kind: "themes", spec: {
      id: "M10-ThemesCalmOrNeon", hookTheme: THEMES.inferno, seed: 10,
      hookLines: [["CALM"], [punch("OR NEON?")]],
      shots: [
        { theme: THEMES.mist, family: "calm" },
        { theme: THEMES.dune, family: "calm" },
        { theme: THEMES.inferno, family: "neon" },
        { theme: THEMES.chrome, family: "neon" },
      ],
      headline: "Calm or neon? You pick.",
    } },
    title: "Calm or neon? Pick one",
    caption: "Team calm or team neon? 🌫️🔥",
    ask: "Calm or neon? Wrong answers only",
  },
  {
    day: 9, slot: "midday", pillar: "Calm",
    video: { kind: "tower", spec: streak({
      id: "M11-CalmAurora", theme: THEMES.aurora, seed: 11, ...calmWords, side: -1,
      hook: [["YOUR"], [punch("DAILY CALM")]], outro: [[punch("{score}"), "FLOORS"], ["UNDER THE AURORA"]],
      headline: "Your daily calm.", tagline: "One tap. Northern lights. Breathe.",
    }) },
    title: "Stacking under the northern lights",
    caption: "Northern lights + perfect drops = peace 🌌",
    ask: "Morning game or night game?",
  },
  {
    day: 9, slot: "evening", pillar: "Fail",
    video: { kind: "tower", spec: collapse({
      id: "M12-FailChrome", theme: THEMES.chrome, seed: 12, warmup: 2,
      hook: [["WAIT"], [punch("FOR IT...")]], headline: "Think you'd do better?",
    }) },
    title: "Wait for it...",
    caption: "Wait for it... 🫠",
    ask: "When did you know it was over?",
  },
  {
    day: 10, slot: "evening", pillar: "Streak",
    video: { kind: "tower", spec: streak({
      id: "M13-StreakInferno", theme: THEMES.inferno, seed: 13,
      hook: [["WATCH IT"], [punch("STRAIGHTEN ITSELF")]], headline: "How tall can YOU build?",
    }) },
    title: "Watch the tower straighten itself",
    caption: "Most satisfying part of the game? This 🔥",
    ask: "Satisfying or nah?",
  },
  {
    day: 11, slot: "evening", pillar: "Rescue",
    video: { kind: "tower", spec: rescue({
      id: "M14-RescueDusk", theme: THEMES.dusk, seed: 14, side: -1,
      hook: [["HOW TO FIX A"], [punch("LEANING TOWER")]], pop: [[punch("GO PERFECT...")]], saved: [[punch("FIXED.")]],
      outro: [["EASY."]], headline: "Could YOU save it?",
    }) },
    title: "How to fix a leaning tower",
    caption: "Tutorial: how to fix a leaning tower 🌇",
    ask: "Next tutorial idea?",
  },
  {
    day: 12, slot: "midday", pillar: "Lives",
    video: { kind: "tower", spec: slips({
      id: "M15-GameOverIce", theme: THEMES.ice, seed: 15, survive: false,
      hook: [["3 LIVES."], [punch("3 MISTAKES.")]], headline: "You'd last longer. Right?",
    }) },
    title: "3 lives, 3 mistakes",
    caption: "Speedrunning losing every life 🧊😭",
    ask: "How long would you last?",
  },
  {
    day: 12, slot: "evening", pillar: "Tall",
    video: { kind: "tower", spec: tall({
      id: "M16-TallGilded", theme: THEMES.gilded, seed: 16, floors: 26,
      hook: [["HOW HIGH"], [punch("CAN YOU GO?")]], outro: [[punch("{score}"), "FLOORS"], ["YOUR TURN"]],
      headline: "How tall can YOU build?",
    }) },
    title: "How high can you go?",
    caption: "Golden tower, still standing ✨",
    ask: "Drop your best score 👇",
  },
  {
    day: 13, slot: "evening", pillar: "Themes",
    video: { kind: "themes", spec: {
      id: "M17-SpotlightLagoon", hookTheme: THEMES.lagoon, seed: 17, play: 4.5,
      hookLines: [["THIS THEME"], [punch("IS SO CALM")]],
      shots: [{ theme: THEMES.lagoon, family: "calm" }],
      headline: "Find your calm.",
    } },
    title: "The calmest theme in the game",
    caption: "Lagoon theme. Bubbles. Kelp. One tap 🫧",
    ask: "Which theme should we show next?",
  },
  {
    day: 14, slot: "evening", pillar: "Streak",
    video: { kind: "tower", spec: streak({
      id: "M18-StreakVapor", theme: THEMES.vapor, seed: 18, side: -1,
      hook: [["PERFECT x5"], [punch("HITS DIFFERENT")]], headline: "Can you go 5 for 5?",
    }) },
    title: "Perfect x5 hits different",
    caption: "Perfect x5 just hits different 💜",
    ask: "What's your record streak?",
  },
  {
    day: 15, slot: "midday", pillar: "Fail",
    video: { kind: "tower", spec: collapse({
      id: "M19-FailDune", theme: THEMES.dune, seed: 19,
      hook: [["IT WAS FINE."], [punch("UNTIL...")]], warn: [["UH OH..."]], after: [["SAND EVERYWHERE."]],
      headline: "Can YOU keep it standing?",
    }) },
    title: "It was fine. Until...",
    caption: "It was fine. Until it wasn't 🏜️",
    ask: "Rate the fall 1 to 10",
  },
  {
    day: 15, slot: "evening", pillar: "Calm",
    video: { kind: "tower", spec: streak({
      id: "M20-CalmMist", theme: THEMES.mist, seed: 20, ...calmWords, wait: 1,
      hook: [["LO-FI"], [punch("STACKING")]], outro: [[punch("{score}"), "FLOORS"], ["IN THE FOG"]],
      headline: "Your daily calm.", tagline: "One tap. Misty pines. Breathe.",
    }) },
    title: "Lo-fi stacking in the fog",
    caption: "Lo-fi beats to stack towers to 🌲",
    ask: "What are you listening to right now?",
  },
  {
    day: 16, slot: "evening", pillar: "Streak",
    video: { kind: "tower", spec: streak({
      id: "M21-StreakToxic", theme: THEMES.toxic, seed: 21, streaks: 1, wait: 1,
      hook: [["ONE TAP."], [punch("FIVE FREE FLOORS.")]], headline: "Can you go 5 for 5?",
    }) },
    title: "One tap. Five free floors.",
    caption: "Land 5 perfects in a row and the game drops 5 floors for free ☢️",
    ask: "Did you know about the free floors?",
  },
  {
    day: 17, slot: "evening", pillar: "Lives",
    video: { kind: "tower", spec: slips({
      id: "M22-ClutchLagoon", theme: THEMES.lagoon, seed: 22, survive: true,
      hook: [["CLUTCH"], [punch("OR CRASH?")]], finale: [[punch("CLUTCH.")]], headline: "Clutch or crash?",
    }) },
    title: "Clutch or crash?",
    caption: "Last life... and then this 🌊",
    ask: "Clutch or crash? 👇",
  },
  {
    day: 18, slot: "midday", pillar: "Themes",
    video: { kind: "themes", spec: {
      id: "M23-ThemesRate", hookTheme: THEMES.synthwave, seed: 23,
      hookLines: [["RATE THESE"], [punch("THEMES 1-10")]],
      shots: [
        { theme: THEMES.gilded, family: "calm" },
        { theme: THEMES.slate, family: "calm" },
        { theme: THEMES.vapor, family: "neon" },
        { theme: THEMES.synthwave, family: "neon" },
      ],
      headline: "14 themes. Which one is you?",
    } },
    title: "Rate these themes 1-10",
    caption: "Rate each one 1 to 10 👇",
    ask: "Rate them in order: Gilded, Slate, Vapor, Synthwave",
  },
  {
    day: 18, slot: "evening", pillar: "Rescue",
    video: { kind: "tower", spec: rescue({
      id: "M24-RescueToxic", theme: THEMES.toxic, seed: 24, side: -1,
      hook: [["DON'T PANIC."], [punch("GO PERFECT.")]], headline: "Could YOU save it?",
    }) },
    title: "Don't panic. Go perfect.",
    caption: "When it leans, don't panic. Go perfect ☢️",
    ask: "Panic or perfect?",
  },
  {
    day: 19, slot: "evening", pillar: "Tall",
    video: { kind: "tower", spec: tall({
      id: "M25-TallIce", theme: THEMES.ice, seed: 25, floors: 34,
      hook: [["MY TALLEST"], [punch("TOWER YET")]], outro: [[punch("{score}"), "FLOORS"], ["BEAT IT"]],
      headline: "Beat my tower.",
    }) },
    title: "My tallest tower yet",
    caption: "New personal best. Beat it 🧊",
    ask: "What's your best? 👇",
  },
  {
    day: 20, slot: "evening", pillar: "Fail",
    video: { kind: "tower", spec: collapse({
      id: "M26-FailSakura", theme: THEMES.sakura, seed: 26, side: -1, warmup: 2,
      hook: [["POV:"], [punch("ONE BAD DROP")]], crash: [[red("NOOO!")]], after: [["PETALS EVERYWHERE."]],
      headline: "Can YOU keep it standing?",
    }) },
    title: "POV: one bad drop",
    caption: "So calm... until it wasn't 🌸💥",
    ask: "Pretty or painful?",
  },
  {
    day: 21, slot: "midday", pillar: "Calm",
    video: { kind: "tower", spec: streak({
      id: "M27-CalmDune", theme: THEMES.dune, seed: 27, ...calmWords, side: -1,
      hook: [["SATISFYING"], [punch("TOWER BUILD")]], outro: [[punch("{score}"), "FLOORS"], ["IN THE SUN"]],
      headline: "Your daily calm.", tagline: "One tap. Warm dunes. Breathe.",
    }) },
    title: "Satisfying tower build",
    caption: "Desert sun, perfect drops ☀️",
    ask: "Which theme should I do next?",
  },
  {
    day: 21, slot: "evening", pillar: "Streak",
    video: { kind: "tower", spec: streak({
      id: "M28-StreakChrome", theme: THEMES.chrome, seed: 28, wait: 2,
      hook: [["TIMING IS"], [punch("EVERYTHING")]], headline: "Can you go 5 for 5?",
    }) },
    title: "Timing is everything",
    caption: "Wait... wait... NOW ⚪",
    ask: "Do you tap early or late?",
  },
  {
    day: 22, slot: "evening", pillar: "Themes",
    video: { kind: "themes", spec: {
      id: "M29-SpotlightInferno", hookTheme: THEMES.inferno, seed: 29, play: 4.5,
      hookLines: [["SUNSET"], [punch("NEON MODE")]],
      shots: [{ theme: THEMES.inferno, family: "neon" }],
      headline: "Pick your vibe.",
    } },
    title: "Sunset neon mode",
    caption: "Inferno theme hits at night 🌆🔥",
    ask: "Neon at night or calm in the morning?",
  },
  {
    day: 23, slot: "evening", pillar: "Fail",
    video: { kind: "tower", spec: collapse({
      id: "M30-FailAurora", theme: THEMES.aurora, seed: 30, side: -1,
      hook: [["LEFT..."], ["LEFT..."], [punch("LEFT...")]], warn: [[punch("TOO FAR LEFT")]], after: [["IT WENT LEFT."]],
      headline: "Can YOU keep it standing?",
    }) },
    title: "Left... left... left...",
    caption: "I knew it was leaning left. I did it anyway 🌌",
    ask: "Where would you have dropped it?",
  },
  {
    day: 24, slot: "midday", pillar: "Lives",
    video: { kind: "tower", spec: slips({
      id: "M31-GameOverInferno", theme: THEMES.inferno, seed: 31, survive: false,
      hook: [["ONE LIFE LEFT."], [punch("NO PRESSURE.")]], headline: "You'd last longer. Right?",
    }) },
    title: "One life left. No pressure.",
    caption: "Three lives went fast 😭🔥",
    ask: "Honestly, how many lives would you have left?",
  },
  {
    day: 24, slot: "evening", pillar: "Streak",
    video: { kind: "tower", spec: streak({
      id: "M32-StreakSakura", theme: THEMES.sakura, seed: 32, side: -1,
      hook: [["THE 5TH PERFECT"], [punch("SOUNDS THE BEST")]], headline: "Can you go 5 for 5?",
    }) },
    title: "The 5th perfect sounds the best",
    caption: "Sound on for the 5th one 🌸🔊",
    ask: "Did it give you chills?",
  },
  {
    day: 25, slot: "evening", pillar: "Rescue",
    video: { kind: "tower", spec: rescue({
      id: "M33-RescueGilded", theme: THEMES.gilded, seed: 33,
      hook: [["SAVED BY"], [punch("5 PERFECTS")]], saved: [[punch("GOLDEN.")]], headline: "Could YOU save it?",
    }) },
    title: "Saved by 5 perfects",
    caption: "Saved it with a perfect streak 👑",
    ask: "Clutch or lucky?",
  },
  {
    day: 26, slot: "evening", pillar: "Tall",
    video: { kind: "tower", spec: tall({
      id: "M34-TallVapor", theme: THEMES.vapor, seed: 34, floors: 28,
      hook: [["BEAT THIS."], [punch("I DARE YOU.")]], outro: [[punch("{score}"), "FLOORS"], ["YOUR MOVE"]],
      headline: "Beat my tower.",
    }) },
    title: "Beat this. I dare you.",
    caption: "Your move 💜",
    ask: "Screenshot your score and reply 👇",
  },
  {
    day: 27, slot: "midday", pillar: "Calm",
    video: { kind: "tower", spec: streak({
      id: "M35-CalmSlate", theme: THEMES.slate, seed: 35, ...calmWords,
      hook: [["MINIMAL."], ["CALM."], [punch("ONE TAP.")]], outro: [[punch("{score}"), "FLOORS"], ["NO NOISE"]],
      headline: "Your daily calm.", tagline: "One tap. Nothing else.",
    }) },
    title: "Minimal. Calm. One tap.",
    caption: "Minimal theme for minimal people ⬛",
    ask: "Minimal or colorful?",
  },
  {
    day: 27, slot: "evening", pillar: "Fail",
    video: { kind: "tower", spec: collapse({
      id: "M36-FailSynthwave", theme: THEMES.synthwave, seed: 36, warmup: 3,
      hook: [["SO"], [punch("CLOSE...")]], crash: [[red("NOOO!")]], after: [["SO CLOSE."]],
      headline: "Can YOU keep it standing?",
    }) },
    title: "So close...",
    caption: "So close. Again. 🌆",
    ask: "One more try?",
  },
  {
    day: 28, slot: "evening", pillar: "Themes",
    video: { kind: "themes", spec: {
      id: "M37-ThemesWhichOne", hookTheme: THEMES.dusk, seed: 37,
      hookLines: [["WHICH ONE"], [punch("ARE YOU?")]],
      shots: [
        { theme: THEMES.dusk, family: "calm" },
        { theme: THEMES.lagoon, family: "calm" },
        { theme: THEMES.sakura, family: "calm" },
        { theme: THEMES.gilded, family: "calm" },
      ],
      headline: "Which one is you?",
    } },
    title: "Which theme are you?",
    caption: "Dusk, Lagoon, Sakura or Gilded? 🌇🌊🌸👑",
    ask: "Comment your theme 👇",
  },
  {
    day: 29, slot: "evening", pillar: "Streak",
    video: { kind: "tower", spec: streak({
      id: "M38-StreakDusk", theme: THEMES.dusk, seed: 38,
      hook: [["DOUBLE"], [punch("STREAK")]], pops: [[[punch("ONE...")]], [[punch("TWO!!")]]], headline: "Can you go 10 for 10?",
    }) },
    title: "Double streak",
    caption: "10 perfects in a row = 10 free floors 🌇",
    ask: "Has anyone gotten 15?",
  },
  {
    day: 30, slot: "midday", pillar: "Tall",
    video: { kind: "tower", spec: tall({
      id: "M39-TallToxic", theme: THEMES.toxic, seed: 39, floors: 32,
      hook: [["CAN YOU"], [punch("REACH 30?")]], outro: [[punch("{score}"), "FLOORS"], ["CAN YOU?"]],
      headline: "Can you reach 30?",
    }) },
    title: "Can you reach 30 floors?",
    caption: "30 floors challenge. Go ☢️",
    ask: "Reply with your score 👇",
  },
  {
    day: 30, slot: "evening", pillar: "Calm",
    video: { kind: "tower", spec: streak({
      id: "M40-CalmGilded", theme: THEMES.gilded, seed: 40, ...calmWords, wait: 1,
      hook: [["GOLDEN HOUR"], [punch("STACKING")]], outro: [[punch("{score}"), "FLOORS"], ["OF GOLD"]],
      headline: "Your daily calm.", tagline: "One tap. Golden hour. Breathe.",
    }) },
    title: "Golden hour stacking",
    caption: "Golden hour, golden tower 👑",
    ask: "Night owl or early bird?",
  },
];

/** Id of the composition that renders a post's video. */
export const videoId = (v: Video): string => (v.kind === "original" ? v.id : v.spec.id);

/** Where the rendered video for a post lives, relative to marketing/. */
export const videoFile = (v: Video): string => (v.kind === "original" ? `out/${v.id}.mp4` : `out/month/${v.spec.id}.mp4`);
