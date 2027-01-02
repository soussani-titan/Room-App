// Opens an exported 3D web page in a browser, uses it and keeps pictures of it.
//
//   EXPORT_SAMPLES=/some/folder swift test --package-path Packages/Core --filter pageHoldsEverything
//   node scripts/check-page.mjs /some/folder/home.html /folder/for/pictures
//
// Needs Playwright with Chromium. Fails when the page reports an error or asks for anything.
import { mkdirSync } from "node:fs";
import { createRequire } from "node:module";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";

const load = createRequire(import.meta.url);
// On GitHub, Chrome is there already.
const { chromium } = load(process.env.CI ? "playwright-core" : "playwright");
const [file, folder = "page-pictures"] = process.argv.slice(2);
mkdirSync(folder, { recursive: true });
const browser = await chromium.launch({ channel: process.env.CI ? "chrome" : undefined, args: ["--enable-unsafe-swiftshader"] });
const problems = [];

async function open(options) {
  const page = await browser.newPage(options);
  page.on("pageerror", error => problems.push(error.message));
  page.on("console", message => { if (message.type() === "error") problems.push(message.text()); });
  page.on("request", request => { if (!/^(file|blob|data):/.test(request.url())) problems.push("asks for " + request.url()); });
  await page.goto(pathToFileURL(resolve(file)).href);
  return page;
}
async function keep(page, name) {
  await page.waitForTimeout(600);
  await page.screenshot({ path: `${folder}/${name}.png` });
}
function expect(isTrue, what) { if (!isTrue) problems.push(what); }

const page = await open({ viewport: { width: 1200, height: 800 } });
const start = Date.now();
await page.waitForSelector("body[data-ready]", { timeout: 60_000 }).catch(() => problems.push("never ready"));
console.log("ready after", Date.now() - start, "ms");
await keep(page, "1-overview");
await page.mouse.move(600, 500);
await page.mouse.down();
await page.mouse.move(300, 420, { steps: 6 });
await page.mouse.up();
await keep(page, "2-turned");
await page.locator("#labels button:visible").first().click();
expect(await page.locator("body.walk").count() === 1, "a room did not open");
await keep(page, "3-room");
await page.keyboard.down("ArrowUp");
await page.waitForTimeout(1200);
await page.keyboard.up("ArrowUp");
await keep(page, "4-walked");
await page.mouse.click(600, 650);
await keep(page, "5-clicked");
await page.getByRole("button", { name: "3D", exact: true }).click();
await page.getByRole("button", { name: "Measure" }).click();
await page.mouse.click(500, 420);
await page.mouse.click(760, 470);
await page.waitForTimeout(600);
expect(/\d/.test(await page.locator("#line text").textContent().catch(() => "")), "nothing was measured");
await keep(page, "6-measured");
await page.getByRole("button", { name: "Measure" }).click();
await page.getByRole("button", { name: "Plans" }).click();
await keep(page, "7-plan");
const floors = page.locator("#levels button");
if (await floors.count() > 1) {
  await floors.nth(1).click();
  await page.getByRole("button", { name: "3D", exact: true }).click();
  await keep(page, "8-upstairs");
}

const phone = await open({ viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true });
await phone.waitForSelector("body[data-ready]", { timeout: 60_000 }).catch(() => problems.push("never ready on a phone"));
await keep(phone, "9-phone");
await phone.getByRole("button", { name: "Walk" }).tap();
await keep(phone, "10-phone-walk");

const plain = await open({ viewport: { width: 1000, height: 900 }, javaScriptEnabled: false });
expect(await plain.locator("figure svg").first().isVisible(), "no plans without scripts");
await keep(plain, "11-without-scripts");

await browser.close();
for (const problem of problems) console.error("PROBLEM:", problem);
process.exit(problems.length ? 1 : 0);
