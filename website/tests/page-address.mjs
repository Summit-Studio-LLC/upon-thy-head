// The receiver's page and the browser around it, in Chromium and WebKit: the tab's title (which the
// browser keeps in its history) never carries a blessing's title or names, and a link corrected in
// the same tab opens without a reload. Needs the site running with local storage:
//   LINKS_LOCAL_DIR=.data/links pnpm start -p 4319      then      node tests/page-address.mjs [origin]
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { sample, share } from "./phone.mjs";

const origin = process.argv[2] ?? "http://localhost:4319";
const require = createRequire(import.meta.url);
const playwrightPath = process.env.PLAYWRIGHT ?? `${process.env.HOME}/.npm/_npx/e41f203b7505f1fb/node_modules/playwright`;
const { chromium, webkit } = require(playwrightPath);

let checks = 0;
const ok = (value, what) => {
  assert.ok(value, what);
  checks++;
};

async function run(name, type) {
  const browser = await type.launch(type === chromium ? { executablePath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" } : {});
  const record = sample();
  const made = await share(origin, record);
  const requests = [];
  const page = async (locale) => {
    const context = await browser.newContext({ locale });
    const p = await context.newPage();
    p.on("request", (r) => requests.push(r.url() + JSON.stringify(r.headers()) + (r.postData() ?? "")));
    return p;
  };
  const state = (p, s) => p.waitForSelector(`body[data-state="${s}"]`, { timeout: 8000 });
  const private_ = [record.title, record.from, record.for].filter(Boolean);

  // 1. The title of the tab, in English and Spanish, says only what every shared link says.
  for (const [locale, title] of [["en-US", "A blessing · Upon Thy Head"], ["es-MX", "Una bendición · Upon Thy Head"]]) {
    const p = await page(locale);
    await p.goto(made.link);
    await state(p, "open");
    ok((await p.textContent(".title")) === record.title, `${name} ${locale}: the blessing opened`);
    const shown = await p.title();
    ok(private_.every((s) => !shown.includes(s)), `${name} ${locale}: the tab's title holds nothing of the blessing: "${shown}"`);
    if (title) ok(shown === title, `${name} ${locale}: the fixed title: "${shown}"`);
    await p.context().close();
  }

  // 2. An incomplete link, corrected in the same tab: the whole link pasted again, which changes
  // only the part after #, so the browser does not reload the page.
  const p = await page("en-US");
  await p.goto(`${origin}/b/${made.id}#${made.key.slice(0, 40)}`);
  await state(p, "key");
  ok((await p.textContent("h1")) === "This link is not complete.", `${name}: the cut link says so`);
  await p.evaluate(() => (window.notReloaded = true));
  await p.goto(made.link);
  ok(await p.evaluate(() => window.notReloaded === true), `${name}: the page was not reloaded`);
  await state(p, "open");
  ok((await p.textContent(".title")) === record.title, `${name}: the corrected link opens in the same tab`);
  // and back to a wrong key: the blessing is taken off the page
  await p.evaluate(() => (location.hash = "nonsense"));
  await state(p, "key");
  ok(!(await p.textContent("body")).includes(record.title), `${name}: a wrong key afterwards shows nothing of the blessing`);
  await p.context().close();

  ok(requests.every((r) => !r.includes(made.key) && !r.includes(made.key.slice(0, 40))), `${name}: no request carried the key`);
  await browser.close();
}

await run("chromium", chromium);
await run("webkit", webkit);
console.log(`${checks} checks passed`);
