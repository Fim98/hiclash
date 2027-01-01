import { cleanup, effect, mount, Text, View, type Bounds, type Point, type Size } from "nsh";
import {
  Application,
  currentWindow,
  displays,
  Menu,
  Tray,
  Window,
} from "nsh/desktop";
import { t } from "nsh/i18n";
import { HiclashCore } from "hiclash-native";
import trayIconCore from "./assets/tray-core.svg";
import trayIconStopped from "./assets/tray-stopped.svg";
import trayIconSys from "./assets/tray-sysproxy.svg";
import trayIconTun from "./assets/tray-tun.svg";
import { Sidebar } from "./src/components/Sidebar";
import { TrayPopover } from "./src/components/TrayPopover";
import { CdnPage } from "./src/pages/CdnPage";
import { ConnectionsPage } from "./src/pages/ConnectionsPage";
import { LogsPage } from "./src/pages/LogsPage";
import { OverviewPage } from "./src/pages/OverviewPage";
import { ProfilesPage } from "./src/pages/ProfilesPage";
import { ProxiesPage } from "./src/pages/ProxiesPage";
import { RulesPage } from "./src/pages/RulesPage";
import { SettingsPage } from "./src/pages/SettingsPage";
import {
  activePage,
  disposeStore,
  formatSpeed,
  initStore,
  popoverRoute,
  snapshot,
  toastText,
  toggleCoreRunning,
  toggleSystemProxy,
} from "./src/store/appStore";
import { Btn } from "./src/ui/primitives";

function positionAtIcon(icon: Bounds, size: Size): Point {
  const inside = (b: Bounds, p: Point) =>
    p.x >= b.origin.x &&
    p.x < b.origin.x + b.size.width &&
    p.y >= b.origin.y &&
    p.y < b.origin.y + b.size.height;
  const display = displays().find((d) => inside(d.bounds, icon.origin)) ?? displays()[0];
  if (!display) return { x: icon.origin.x, y: icon.origin.y + icon.size.height + 6 };
  const area = display.visibleBounds;
  const below = icon.origin.y < area.origin.y + area.size.height / 2;
  const x = icon.origin.x + (icon.size.width - size.width) / 2;
  const y = below ? icon.origin.y + icon.size.height + 6 : icon.origin.y - size.height - 6;
  const clamp = (v: number, min: number, max: number) => Math.min(Math.max(v, min), max);
  return {
    x: clamp(x, area.origin.x, area.origin.x + area.size.width - size.width),
    y: clamp(y, area.origin.y, area.origin.y + area.size.height - size.height),
  };
}

function openTrayPopover(bounds: Bounds | null) {
  const existing = Window.get("tray-panel");
  if (existing && existing.state()?.visible) {
    existing.close();
    return;
  }
  popoverRoute.set("home");
  const size = { width: 296, height: 360 };
  const pos = bounds ? positionAtIcon(bounds, size) : "center";
  Window.open(TrayPopover, {
    id: "tray-panel",
    kind: "popup",
    defaultSize: size,
    defaultPosition: pos,
    sizeToContent: "height",
    backdrop: "none",
    transparent: true,
    shadow: true,
    closeOnBlur: true,
    closeOnEscape: true,
    resizable: false,
  }).focus();
}

function MainApp() {
  const win = currentWindow();
  win.set({
    closeOnPress: false,
    titleBar: { style: "hidden", height: 38, controlsOffset: { x: 14, y: 12 } },
  });
  win.on("closePress", () => win.hide());

  initStore();
  const stopReopen = Application.on("reopen", () => win.focus());
  const stopQuit = Application.on("quit", () => HiclashCore.stopCoreSync());
  cleanup(() => {
    stopReopen();
    stopQuit();
    disposeStore();
  });

  Menu.setApplicationMenu([
    {
      label: "hiclash",
      submenu: [
        { role: "about" },
        { type: "separator" },
        {
          label: t("common.menu_settings"),
          shortcut: "mod+,",
          onSelect: () => {
            activePage.set("settings");
            win.focus();
          },
        },
        { type: "separator" },
        { role: "hide" },
        { role: "quit" },
      ],
    },
    {
      label: t("common.menu_edit"),
      submenu: [
        { role: "undo" },
        { role: "redo" },
        { type: "separator" },
        { role: "cut" },
        { role: "copy" },
        { role: "paste" },
        { role: "selectAll" },
      ],
    },
  ]);

  effect(() => {
    const s = snapshot();
    const icon = !s.running
      ? trayIconStopped
      : s.tun_enabled
      ? trayIconTun
      : s.system_proxy
      ? trayIconSys
      : trayIconCore;
    const tip = s.running
      ? `hiclash · ${s.listen_addr} · ↑ ${formatSpeed(s.upload_speed)} ↓ ${formatSpeed(s.download_speed)}`
      : t("tray.stopped_tip");

    Tray.set({
      icon,
      tooltip: tip,
      onClick: (e) => openTrayPopover(e.bounds),
      menu: [
        { label: t("common.main_window"), onSelect: () => win.focus() },
        {
          label: s.running ? t("common.stop") : t("common.start"),
          onSelect: () => void toggleCoreRunning(),
        },
        {
          label: t("status.sys_proxy"),
          checked: s.system_proxy,
          onSelect: () => void toggleSystemProxy(),
        },
        { type: "separator" },
        { role: "quit" },
      ],
    });
  });

  const rightInset = () => Math.max(18, win.titleBar().right + 12);

  return (
    <View class="flex-1 flex-row bg-transparent">
      <Sidebar />

      <View class="relative flex-1 bg-white dark:bg-[#11131A]">
        {/* Invisible top drag bar with floating Quick Panel button */}
        <View
          desktop={{ windowDrag: true }}
          class="h-11 flex-row items-center justify-end px-4"
          style={{ paddingRight: rightInset() }}
        >
          <Btn
            label={t("common.quick_panel")}
            icon="window"
            variant="ghost"
            size="sm"
            onPress={() => openTrayPopover(null)}
          />
        </View>

        <View class="flex-1">
          <If when={activePage() === "overview"}><OverviewPage /></If>
          <If when={activePage() === "proxies"}><ProxiesPage /></If>
          <If when={activePage() === "profiles"}><ProfilesPage /></If>
          <If when={activePage() === "cdn"}><CdnPage /></If>
          <If when={activePage() === "connections"}><ConnectionsPage /></If>
          <If when={activePage() === "logs"}><LogsPage /></If>
          <If when={activePage() === "rules"}><RulesPage /></If>
          <If when={activePage() === "settings"}><SettingsPage /></If>
        </View>

        {/* Bottom Toast */}
        <If when={Boolean(toastText())}>
          <View class="absolute bottom-4 left-1/2 -translate-x-1/2 rounded-full bg-zinc-900 px-4 py-1.5 dark:bg-zinc-100">
            <Text class="text-xs font-semibold text-white dark:text-zinc-900">{toastText() ?? ""}</Text>
          </View>
        </If>
      </View>
    </View>
  );
}

mount(() => (
  <Window
    id="main"
    title="hiclash"
    defaultSize={{ width: 1040, height: 672 }}
    minSize={{ width: 820, height: 540 }}
    titleBar={{ style: "hidden", height: 38, controlsOffset: { x: 14, y: 12 } }}
    backdrop="window"
    restoreBounds
  >
    <MainApp />
  </Window>
));
