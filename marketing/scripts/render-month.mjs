// Renders the month's new posts to out/month/<id>.mp4. Finished files are skipped, so a stopped run
// picks up where it left off; pass ids to render (or re-render) only those. The original ads in
// out/*.mp4 are never touched.
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync } from "node:fs";
import { POSTS, videoFile, videoId } from "../src/clips/month.ts";

const only = process.argv.slice(2);
const posts = POSTS.filter((p) => p.video.kind !== "original").filter((p) => only.length === 0 || only.includes(videoId(p.video)));
mkdirSync("out/month", { recursive: true });

let done = 0;
for (const post of posts) {
  const id = videoId(post.video);
  const file = videoFile(post.video);
  done++;
  if (only.length === 0 && existsSync(file)) {
    console.log(`[${done}/${posts.length}] ${id}: already rendered`);
    continue;
  }
  console.log(`[${done}/${posts.length}] ${id}`);
  const result = spawnSync("pnpm", ["exec", "remotion", "render", id, file, "--log=error"], { stdio: "inherit", shell: true });
  if (result.status !== 0) {
    console.error(`Rendering ${id} failed with exit code ${result.status}`);
    process.exit(result.status ?? 1);
  }
}
console.log("Month rendered to out/month/");
