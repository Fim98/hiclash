import { Image, Scroll, Text, View } from "nsh";
import { Button } from "nsh/base";
import { currentWindow } from "nsh/desktop";
import { t } from "nsh/i18n";
import brandIcon from "../../assets/icon.png";
import { activePage, formatSpeed, packageUpdate, snapshot } from "../store/appStore";
import type { PageId } from "../types";
import { Icon } from "../ui/icons";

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
  const topSafe = () => (win.titleBar().left > 0 ? 36 : 12);

  return (
    <View class="w-52 border-r border-zinc-900/8 bg-[#F7F8FC] dark:border-white/8 dark:bg-[#101218]">
      {/* Invisible drag zone matching hidden titleBar traffic lights safe area */}
      <View
        desktop={{ windowDrag: true }}
        style={{ height: topSafe(), paddingLeft: 14, justifyContent: "center" }}
      />

      {/* Brand Block */}
      <View
        desktop={{ windowDrag: true }}
        class="mx-3 mb-2 flex-row items-center gap-2.5 border-b border-zinc-900/8 pb-3 dark:border-white/8"
      >
        <Image
          src={brandIcon}
          class="h-8 w-8 rounded-lg"
          style={{ opacity: snapshot().running ? 1 : 0.6 }}
        />
        <View class="flex-1 gap-0.5">
          <Text class="text-[13.5px] font-bold text-zinc-900 dark:text-zinc-100">{t("app.name")}</Text>
          <Text class="text-[11px] text-zinc-500 dark:text-zinc-400" style={{ numberOfLines: 1 }}>
            {snapshot().core_version}
          </Text>
        </View>
      </View>

      <Scroll class="flex-1 px-2.5">
        <View class="gap-1 pb-2">
          <Each of={NAV_ITEMS} key={(it) => it.id}>
            {(item) => {
              const current = () => activePage() === item().id;
              const badge = () => {
                const s = snapshot();
                if (item().id === "proxies" && s.proxies.length > 0) return String(s.proxies.length);
                if (item().id === "profiles" && s.profiles.length > 0) return String(s.profiles.length);
                if (item().id === "connections" && s.connections.length > 0) return String(s.connections.length);
                if (item().id === "settings" && packageUpdate()) return "OTA";
                return "";
              };
              return (
                <Button
                  onPress={() => activePage.set(item().id)}
                  class={`flex-row items-center justify-between rounded-lg px-2.5 py-2 ${
                    current()
                      ? "bg-[#6C4DFF]/12 dark:bg-[#8E75FF]/18"
                      : "hover:bg-zinc-900/5 dark:hover:bg-white/6"
                  }`}
                >
                  <View class="flex-row items-center gap-2.5">
                    <View
                      class={`h-3.5 w-1 rounded-full ${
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
                          : "font-medium text-zinc-600 dark:text-zinc-400"
                      }`}
                    >
                      {t(item().labelKey)}
                    </Text>
                  </View>
                  <If when={Boolean(badge())}>
                    <View class="rounded-full bg-zinc-200/80 px-1.5 py-0.5 dark:bg-white/10">
                      <Text class="text-[10px] font-semibold text-zinc-600 dark:text-zinc-300">
                        {badge()}
                      </Text>
                    </View>
                  </If>
                </Button>
              );
            }}
          </Each>
        </View>
      </Scroll>

      {/* Bottom Live Telemetry Pill */}
      <View class="m-2.5 rounded-xl border border-zinc-900/8 bg-zinc-200/60 p-2.5 dark:border-white/8 dark:bg-[#1B1E28]">
        <View class="mb-1 flex-row items-center justify-between">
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
            <Text class="text-[11px] font-semibold text-zinc-700 dark:text-zinc-200">
              {!snapshot().running
                ? t("status.stopped")
                : snapshot().tun_enabled
                ? t("status.tun")
                : snapshot().system_proxy
                ? t("status.sys_proxy")
                : t("status.core_only")}
            </Text>
          </View>
          <Text class="text-[10.5px] font-semibold text-zinc-500 dark:text-zinc-400">
            {snapshot().mode.toUpperCase()}
          </Text>
        </View>
        <View class="flex-row items-center justify-between">
          <Text class="text-[11px] text-zinc-500 dark:text-zinc-400">
            {`↑ ${formatSpeed(snapshot().upload_speed)}`}
          </Text>
          <Text class="text-[11px] text-zinc-500 dark:text-zinc-400">
            {`↓ ${formatSpeed(snapshot().download_speed)}`}
          </Text>
        </View>
      </View>
    </View>
  );
}
