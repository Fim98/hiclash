import { expect, open, test } from "nsh/test";

test("renders main window and navigates across commercial pages", async () => {
  const app = await open("./App.tsx");
  const initialTexts = app.texts();
  expect(initialTexts).toContain("hiclash");

  const isZh = initialTexts.includes("仪表盘");
  const proxiesLabel = isZh ? "代理节点" : "Proxies";
  const cdnLabel = isZh ? "CDN 优选" : "CDN Optimizer";
  const settingsLabel = isZh ? "设置与更新" : "Settings & OTA";

  await app.press(proxiesLabel);
  expect(app.texts()).toContain(proxiesLabel);

  await app.press(cdnLabel);
  expect(app.texts()).toContain(isZh ? "优选域名池" : "Preferred Host Pool");

  await app.press(settingsLabel);
  expect(app.texts()).toContain(isZh ? "双层热更新" : "Dual-Layer Updater");
});
