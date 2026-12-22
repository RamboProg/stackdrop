import assert from "node:assert/strict";
import { test } from "node:test";
import { buildClip, finalScore } from "./clip.ts";
import { POSTS, videoId } from "./month.ts";

test("every tower post reaches the events its captions and ending use", () => {
  const problems: string[] = [];
  for (const post of POSTS) {
    if (post.video.kind !== "tower") continue;
    const { spec } = post.video;
    try {
      const clip = buildClip(spec);
      for (const cue of spec.cues) {
        clip.frameOf(cue.from);
        if (cue.to !== undefined) clip.frameOf(cue.to);
      }
      const seconds = clip.duration / 60;
      if (seconds < 8 || seconds > 25) problems.push(`${spec.id}: ${seconds.toFixed(1)}s long`);
      if (spec.id.includes("Tall") && finalScore(clip) < spec.startFloors!) problems.push(`${spec.id}: tower shrank`);
    } catch (e) {
      problems.push(e instanceof Error ? e.message : String(e));
    }
  }
  assert.deepEqual(problems, []);
});

test("the month has 40 posts with unique videos, two on every third day", () => {
  assert.equal(POSTS.length, 40);
  assert.equal(new Set(POSTS.map((p) => videoId(p.video))).size, 40);
  for (let day = 1; day <= 30; day++) {
    assert.equal(POSTS.filter((p) => p.day === day).length, day % 3 === 0 ? 2 : 1, `day ${day}`);
  }
});
