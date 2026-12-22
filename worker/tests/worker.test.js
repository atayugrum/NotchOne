// Runs the whole worker in Node, with stand-ins for Cloudflare's assets and database:
//     node --test worker/tests/*.test.js
import assert from "node:assert/strict";
import { createHash, timingSafeEqual } from "node:crypto";
import { readFile, readdir } from "node:fs/promises";
import { test } from "node:test";
import worker from "../index.js";
import { summary } from "../stats.js";

// Only Workers have this one.
crypto.subtle.timingSafeEqual ??= (a, b) => timingSafeEqual(Buffer.from(a), Buffer.from(b));

const site = "https://notchone.one";
const key = "test-key";
const release = { tag_name: "v0.9.9", assets: [{ name: "NotchOne-0.9.9.zip" }, { name: "NotchOne-0.9.9.dmg" }] };
const pages = {
  "/": ["<!doctype html>", "text/html; charset=utf-8"],
  "/style.css": ["body {}", "text/css"],
  "/update.json": [JSON.stringify(release), "application/json"],
};
const person = {
  "sec-fetch-mode": "navigate",
  "user-agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 Version/27.0 Safari/605.1.15",
};

/// One request to the worker: its response, and what it counted as "metric=value".
async function send(path, { headers = {}, method = "GET", files = pages, country = "TR", stats = key } = {}) {
  const counted = [];
  const pending = [];
  const env = {
    STATS_KEY: stats,
    ASSETS: {
      fetch: async (input) => {
        const file = files[new URL(input.url ?? input).pathname];
        return file ? new Response(file[0], { headers: { "content-type": file[1] } }) : new Response("Not found", { status: 404 });
      },
    },
    DB: {
      prepare: () => ({
        bind: (...values) => ({
          run: async () => { counted.push(`${values[1]}=${values[2]}`); },
          all: async () => ({ results: [] }),
        }),
      }),
    },
  };
  const request = new Request(site + path, { headers, method });
  request.cf = { country };
  const response = await worker.fetch(request, env, { waitUntil: (work) => pending.push(work) });
  await Promise.all(pending);
  return { response, counted };
}

test("the download button leads to the installer, and counts people", async () => {
  const { response, counted } = await send("/download", { headers: person });
  assert.equal(response.status, 302);
  assert.equal(response.headers.get("location"), `${site}/downloads/NotchOne-0.9.9.dmg`);
  assert.deepEqual(counted, ["person-download=TR"]);
});

test("a crawler gets the download too, uncounted", async () => {
  const { response, counted } = await send("/download", { headers: { ...person, "user-agent": "Googlebot/2.1" } });
  assert.equal(response.status, 302);
  assert.deepEqual(counted, []);
});

test("without a release there is no download", async () => {
  const { "/update.json": _, ...rest } = pages;
  assert.equal((await send("/download", { files: rest })).response.status, 404);
  const zipOnly = { ...pages, "/update.json": ['{"assets":[{"name":"NotchOne.zip"}]}', "application/json"] };
  assert.equal((await send("/download", { files: zipOnly })).response.status, 404);
});

test("the app's update check counts its build, not a Debug build's or a browser's", async () => {
  const app = { "user-agent": "NotchOne/16 CFNetwork/3860.100.1 Darwin/27.3.0" };
  const { response, counted } = await send("/update.json", { headers: app });
  assert.deepEqual(await response.json(), release);
  assert.deepEqual(counted, ["app-check=TR", "app-build=16"]);
  assert.deepEqual((await send("/update.json", { headers: { ...app, "x-notchone-debug": "1" } })).counted, []);
  assert.deepEqual((await send("/update.json", { headers: person })).counted, []);
});

test("a visit is a person opening a page, with where they came from", async () => {
  const counted = async (path, headers) => (await send(path, { headers: { ...person, ...headers } })).counted;
  assert.deepEqual(await counted("/", {}), ["person-visit=TR", "person-referrer=direct"]);
  assert.deepEqual(await counted("/", { referer: "https://www.reddit.com/r/macapps?x=1" }), ["person-visit=TR", "person-referrer=reddit.com"]);
  assert.deepEqual(await counted("/", { referer: `${site}/privacy` }), ["person-visit=TR"]);
  assert.deepEqual(await counted("/", { "sec-purpose": "prefetch" }), []);
  assert.deepEqual(await counted("/style.css", {}), []);
  assert.deepEqual(await counted("/missing", {}), []);
  assert.deepEqual((await send("/")).counted, []);
});

test("every response carries the security headers; the page rules go on pages only", async () => {
  for (const path of ["/", "/style.css", "/update.json", "/download", "/panel", "/missing"]) {
    const { headers } = (await send(path)).response;
    assert.equal(headers.get("strict-transport-security"), "max-age=31536000", path);
    assert.equal(headers.get("x-content-type-options"), "nosniff", path);
    assert.ok(headers.get("referrer-policy"), path);
    assert.ok(headers.get("permissions-policy"), path);
  }
  const page = (await send("/")).response.headers;
  assert.match(page.get("content-security-policy"), /default-src 'none'.*frame-ancestors 'none'/);
  assert.equal(page.get("x-frame-options"), "DENY");
  assert.equal((await send("/style.css")).response.headers.get("content-security-policy"), null);
});

test("the panel keeps its own rules, and its numbers need the key", async () => {
  const page = (await send("/panel")).response.headers;
  assert.match(page.get("content-security-policy"), /script-src 'unsafe-inline'/);
  assert.equal(page.get("referrer-policy"), "no-referrer");
  assert.equal(page.get("cache-control"), "no-store");

  const ask = (authorization, stats) => send("/panel/data", { method: "POST", headers: authorization ? { authorization } : {}, stats });
  const [none, wrong, unset, right] = await Promise.all([ask(), ask("Bearer nope"), ask("Bearer undefined", ""), ask(`Bearer ${key}`)]);
  assert.deepEqual([none, wrong, unset, right].map(({ response }) => response.status), [401, 401, 401, 200]);
  assert.equal((await right.response.json()).daily.length, 30);
  assert.equal((await send("/panel/data", { headers: { authorization: `Bearer ${key}` } })).response.status, 404);
});

test("the summary adds up days, countries and builds", async () => {
  const today = new Date().toISOString().slice(0, 10);
  const row = (metric, value, n) => ({ day: today, metric, value, n });
  const results = [row("person-visit", "TR", 3), row("person-visit", "DE", 5), row("person-download", "TR", 2), row("app-build", "16", 4), row("visit", "US", 99)];
  const data = await summary({ DB: { prepare: () => ({ bind: () => ({ all: async () => ({ results }) }) }) } });
  assert.equal(data.totals.visits, 8);
  assert.equal(data.totals.downloads, 2);
  assert.deepEqual(data.visitCountries, [{ name: "DE", n: 5 }, { name: "TR", n: 3 }]);
  assert.deepEqual(data.builds, [{ name: "16", n: 4 }]);
  assert.equal(data.daily.at(-1).visits, 8);
});

test("each inline script in the pages is one the security policy allows", async () => {
  const policy = (await send("/")).response.headers.get("content-security-policy");
  const folder = new URL("../../website/", import.meta.url);
  const names = (await readdir(folder)).filter((name) => name.endsWith(".html"));
  assert.ok(names.length > 0);
  for (const name of names) {
    const html = await readFile(new URL(name, folder), "utf8");
    for (const [, attributes, script] of html.matchAll(/<script([^>]*)>([\s\S]*?)<\/script>/g)) {
      if (/\bsrc=|application\/ld\+json/.test(attributes)) continue;
      const hash = createHash("sha256").update(script).digest("base64");
      assert.ok(policy.includes(`'sha256-${hash}'`), `${name}: an inline script the policy blocks`);
    }
    assert.doesNotMatch(html, /\son[a-z]+="/, `${name}: an inline handler the policy blocks`);
  }
});

test("the update feed names one version throughout", async () => {
  const feed = JSON.parse(await readFile(new URL("../../website/update.json", import.meta.url), "utf8"));
  const version = feed.tag_name.replace(/^v/, "");
  assert.deepEqual(feed.assets.map((asset) => asset.name).sort(), [`NotchOne-${version}.dmg`, `NotchOne-${version}.zip`]);
  for (const asset of feed.assets) assert.equal(asset.browser_download_url, `${site}/downloads/${asset.name}`);
});
