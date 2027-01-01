import { Image, Scroll, Text, View } from "nsh";
import { Button } from "nsh/base";
import { currentWindow } from "nsh/desktop";
import { t } from "nsh/i18n";
import brandIcon from "../../assets/icon.png";
import { activePage, formatSpeed, packageUpdate, snapshot } from "../store/appStore";
import type { PageId } from "../types";
import { Icon } from "../ui/icons";
import { INTERACTIVE_TRANSITION, SQUIRCLE, TABULAR_NUMS } from "../ui/primitives";

const NAV_ITEMS: { id: PageId; labelKey: "nav.overview" | "nav.proxies" | "nav.profiles" | "nav.cdn" | "nav.connections" | "nav.logs" | "nav.rules" | "nav.settings" }[] = [
  { id: "overview", labelKey: "nav.overview" },
  { id: "proxies", labelKey: "nav.proxies" },
  { id: "profiles", labelKey: "nav.profiles" },
  { id: "cdn", labelKey: "nav.cdn" },
  { id: "connections", labelKey: "nav.connections" },
  { id: "logs", labelKey: "nav.logs" },
  { id: "rules", labelKey: "nav.rules" },
  { id: "settings", labelKey: "nav.settings" },
];

export function Sidebar() {
  const win = currentWindow();
  const topSafe = () => (win.titleBar().left > 0 ? 38 : 14);
  const modeLabel = () => {
    const m = snapshot().mode;
    return m === "global" ? t("mode.global") : m === "direct" ? t("mode.direct") : t("mode.rule");
  };

  return (
    <View
      macos={{ backdrop: { material: "sidebar", blending: "behindWindow", state: "followsWindowActiveState" } }}
      class="w-52 border-r border-zinc-900/7 bg-[#F4F5FA]/62 dark:border-white/8 dark:bg-[#11131A]/68"
    >
      {/* Invisible drag zone matching hidden titleBar traffic lights safe area */}
      <View
        desktop={{ windowDrag: true }}
        style={{ height: topSafe(), paddingLeft: 14, justifyContent: "center" }}
      />

      {/* Brand Wordmark */}
      <View
        desktop={{ windowDrag: true }}
        class="mx-3.5 mb-2.5 flex-row items-center gap-2.5 border-b border-zinc-900/7 pb-3 dark:border-white/8"
      >
        <Image
          src={brandIcon}
          class="h-8 w-8 rounded-[9px]"
          style={[SQUIRCLE, { opacity: snapshot().running ? 1 : 0.6 }]}
        />
        <View class="flex-1 gap-0.5">
          <Text
            class="text-[14.5px] font-bold text-zinc-900 dark:text-zinc-100"
            style={{ letterSpacing: -0.3 }}
          >
            {t("app.name")}
          </Text>
          <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400" style={[TABULAR_NUMS, { numberOfLines: 1 }]}>
            {snapshot().core_version}
          </Text>
        </View>
      </View>

      <Scroll class="flex-1 px-2.5">
        <View class="gap-0.5 pb-2">
          <Each of={NAV_ITEMS} key={(it) => it.id}>
            {(item) => {
              const current = () => activePage() === item().id;
              const count = () => {
                const s = snapshot();
                if (item().id === "proxies" && s.proxies.length > 0) return String(s.proxies.length);
                if (item().id === "profiles" && s.profiles.length > 0) return String(s.profiles.length);
                if (item().id === "connections" && s.connections.length > 0) return String(s.connections.length);
                return "";
              };
              const hasOta = () => item().id === "settings" && Boolean(packageUpdate());
              return (
                <Button
                  onPress={() => activePage.set(item().id)}
                  class={`flex-row items-center justify-between rounded-[9px] px-2.5 py-[7px] ${
                    current()
                      ? "bg-[#6C4DFF]/12 dark:bg-[#8E75FF]/18"
                      : "hover:bg-zinc-900/5 dark:hover:bg-white/6"
                  }`}
                  style={[SQUIRCLE, INTERACTIVE_TRANSITION]}
                >
                  <View class="flex-row items-center gap-2.5">
                    <View
                      class={`h-3.5 w-[3px] rounded-full ${
                        current() ? "bg-[#6C4DFF] dark:bg-[#8E75FF]" : "bg-transparent"
                      }`}
                    />
                    <Icon
                      name={item().id}
                      size={14}
                      tone={current() ? "accent" : "secondary"}
                    />
                    <Text
                      class={`text-[12.5px] ${
                        current()
                          ? "font-semibold text-[#6C4DFF] dark:text-[#A491FF]"
                          : "font-medium text-zinc-600 dark:text-zinc-300"
                      }`}
                    >
                      {t(item().labelKey)}
                    </Text>
                  </View>
                  <If when={hasOta()}>
                    <View class="h-1.5 w-1.5 rounded-full bg-[#6C4DFF] dark:bg-[#A491FF]" />
                  </If>
                  <If when={!hasOta() && Boolean(count())}>
                    <Text
                      class={`text-[11.5px] ${
                        current()
                          ? "font-semibold text-[#6C4DFF] dark:text-[#A491FF]"
                          : "font-medium text-zinc-400 dark:text-zinc-500"
                      }`}
                      style={TABULAR_NUMS}
                    >
                      {count()}
                    </Text>
                  </If>
                </Button>
              );
            }}
          </Each>
        </View>
      </Scroll>

      {/* Bottom Live Telemetry Bar (no nested card cage) */}
      <View class="mx-3.5 border-t border-zinc-900/7 py-3 dark:border-white/8">
        <View class="mb-1.5 flex-row items-center justify-between">
          <View class="flex-row items-center gap-1.5">
            <View
              class={`h-2 w-2 rounded-full ${
                !snapshot().running
                  ? "bg-zinc-400"
                  : snapshot().tun_enabled
                  ? "bg-[#6C4DFF]"
                  : "bg-emerald-500"
              }`}
            />
            <Text class="text-[11.5px] font-semibold text-zinc-800 dark:text-zinc-200">
              {!snapshot().running
                ? t("status.stopped")
                : snapshot().tun_enabled
                ? t("status.tun")
                : snapshot().system_proxy
                ? t("status.sys_proxy")
                : t("status.core_only")}
            </Text>
          </View>
          <Text class="text-[11.5px] font-medium text-zinc-500 dark:text-zinc-400">
            {modeLabel()}
          </Text>
        </View>
        <View class="flex-row items-center justify-between">
          <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400" style={TABULAR_NUMS}>
            {`↑ ${formatSpeed(snapshot().upload_speed)}`}
          </Text>
          <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400" style={TABULAR_NUMS}>
            {`↓ ${formatSpeed(snapshot().download_speed)}`}
          </Text>
        </View>
      </View>
    </View>
  );
}
