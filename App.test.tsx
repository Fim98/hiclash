import { expect, open, test } from "nsh/test";

test("starts in menu bar and navigates main window after reopen", async () => {
  const app = await open("./App.tsx", { platform: "macos" });
  expect(app.window("main").state()).toBeNull();

  await app.reopen();
  const initialTexts = app.texts();
  expect(initialTexts).toContain("hiclash");

  const isZh = initialTexts.includes("仪表盘");
  const proxiesLabel = isZh ? "代理节点" : "Proxies";
  const profilesLabel = isZh ? "订阅与自建" : "Profiles";
  const settingsLabel = isZh ? "设置与更新" : "Settings & OTA";

  await app.press(proxiesLabel);
  expect(app.texts()).toContain(proxiesLabel);

  await app.press(profilesLabel);
  expect(app.texts()).toContain(isZh ? "全部更新" : "Update All");

  await app.press(settingsLabel);
  expect(app.texts()).toContain(isZh ? "双层热更新" : "Dual-Layer Updater");
});
