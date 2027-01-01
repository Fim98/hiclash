import { Image, Scroll, Text, View } from "nsh";
import { Button } from "nsh/base";
import { currentWindow, Window } from "nsh/desktop";
import { t } from "nsh/i18n";
import brandIcon from "../../assets/icon.png";
import {
  activateProfile,
  activePage,
  activeProfile,
  applyCdnHost,
  copyProxyEnvCmd,
  formatSpeed,
  packageUpdate,
  popoverGroup,
  popoverRoute,
  preferredHosts,
  probeCdnPool,
  setRoutingMode,
  snapshot,
  switchProxyNode,
  testGroupNodes,
  toggleCoreRunning,
  toggleSystemProxy,
  toggleTunMode,
} from "../store/appStore";
import { Btn, DelayPill, Pill, Segmented, SwitchRow } from "../ui/primitives";

export function TrayPopover() {
  const popupWin = currentWindow();

  const openMain = (page?: "overview" | "settings") => {
    if (page) activePage.set(page);
    Window.get("main")?.focus();
    popupWin.close();
  };

  return (
    <View class="flex-1 bg-white dark:bg-[#181B24]">
      <If when={popoverRoute() === "home"}>
        <View class="flex-1">
          {/* Header */}
          <View class="flex-row items-center justify-between border-b border-zinc-900/8 px-3.5 py-3 dark:border-white/8">
            <Button
              onPress={() => popoverRoute.set("core")}
              class="flex-1 flex-row items-center gap-2.5"
            >
              <Image
                src={brandIcon}
                class="h-9 w-9 rounded-xl"
                style={{ opacity: snapshot().running ? 1 : 0.55 }}
              />
              <View class="gap-0.5">
                <Text class="text-[13.5px] font-bold text-zinc-900 dark:text-zinc-100">hiclash</Text>
                <View class="flex-row items-center gap-1.5">
                  <View class={`h-1.5 w-1.5 rounded-full ${snapshot().running ? "bg-emerald-500" : "bg-zinc-400"}`} />
                  <Text class="text-[11px] text-zinc-500 dark:text-zinc-400">
                    {snapshot().running ? t("status.running") : t("status.stopped")}
                  </Text>
                </View>
              </View>
            </Button>
            <Btn label={t("common.main_window")} size="sm" onPress={() => openMain("overview")} />
          </View>

          {/* Port & Speed */}
          <View class="flex-row items-center justify-between border-b border-zinc-900/8 px-3.5 py-2.5 dark:border-white/8">
            <View class="gap-0.5">
              <Text class="text-[12px] font-semibold text-zinc-900 dark:text-zinc-100">
                {snapshot().listen_addr}
              </Text>
              <Text class="text-[11px] text-zinc-500 dark:text-zinc-400">
                {`↑ ${formatSpeed(snapshot().upload_speed)} · ↓ ${formatSpeed(snapshot().download_speed)}`}
              </Text>
            </View>
            <Btn label="Env" size="sm" onPress={() => void copyProxyEnvCmd()} />
          </View>

          {/* Mode + Switches */}
          <View class="gap-2 border-b border-zinc-900/8 px-3.5 py-2.5 dark:border-white/8">
            <Segmented
              items={[
                { id: "rule", label: t("mode.rule") },
                { id: "global", label: t("mode.global") },
                { id: "direct", label: t("mode.direct") },
              ]}
              value={snapshot().mode}
              onSelect={(m) => void setRoutingMode(m)}
            />
            <SwitchRow
              title={t("status.sys_proxy")}
              checked={snapshot().system_proxy}
              green
              onChange={() => void toggleSystemProxy()}
            />
            <SwitchRow
              title={t("status.tun")}
              checked={snapshot().tun_enabled}
              onChange={() => void toggleTunMode()}
            />
          </View>

          {/* Quick Groups */}
          <Scroll class="flex-1 px-2 py-1.5">
            <View class="gap-0.5">
              <Each of={snapshot().groups.slice(0, 4)} key={(g) => g.name}>
                {(grp) => (
                  <Button
                    onPress={() => {
                      popoverGroup.set(grp().name);
                      popoverRoute.set("group");
                    }}
                    class="flex-row items-center justify-between rounded-lg px-2.5 py-2 hover:bg-zinc-900/5 dark:hover:bg-white/6"
                  >
                    <Text class="text-[12.5px] font-medium text-zinc-900 dark:text-zinc-100">
                      {grp().name}
                    </Text>
                    <Text class="max-w-36 text-[11.5px] text-zinc-500 dark:text-zinc-400" style={{ numberOfLines: 1 }}>
                      {`${grp().now} ›`}
                    </Text>
                  </Button>
                )}
              </Each>
            </View>

            <View class="mt-1 border-t border-zinc-900/8 pt-1 dark:border-white/8">
              <Button
                onPress={() => popoverRoute.set("profiles")}
                class="flex-row items-center justify-between rounded-lg px-2.5 py-2 hover:bg-zinc-900/5 dark:hover:bg-white/6"
              >
                <Text class="text-[12.5px] text-zinc-800 dark:text-zinc-200">{t("nav.profiles")}</Text>
                <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400">
                  {`${activeProfile()?.name ?? "Default"} ›`}
                </Text>
              </Button>
              <Button
                onPress={() => popoverRoute.set("cdn")}
                class="flex-row items-center justify-between rounded-lg px-2.5 py-2 hover:bg-zinc-900/5 dark:hover:bg-white/6"
              >
                <Text class="text-[12.5px] text-zinc-800 dark:text-zinc-200">{t("nav.cdn")}</Text>
                <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400">›</Text>
              </Button>
            </View>
          </Scroll>

          <If when={Boolean(packageUpdate())}>
            <Button
              onPress={() => openMain("settings")}
              class="flex-row items-center justify-between border-t border-[#6C4DFF]/20 bg-[#6C4DFF]/10 px-3 py-2"
            >
              <Text class="text-[11.5px] font-semibold text-[#6C4DFF] dark:text-[#A491FF]">
                {`OTA v${packageUpdate()?.version ?? ""} Ready`}
              </Text>
              <Text class="text-[11px] font-semibold text-[#6C4DFF] dark:text-[#A491FF]">Upgrade →</Text>
            </Button>
          </If>
        </View>
      </If>

      {/* Group Drill-down */}
      <If when={popoverRoute() === "group"}>
        <View class="flex-1">
          <View class="flex-row items-center justify-between border-b border-zinc-900/8 px-3 py-2.5 dark:border-white/8">
            <Btn label={t("common.back")} size="sm" onPress={() => popoverRoute.set("home")} />
            <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">{popoverGroup()}</Text>
            <Btn label="Test" size="sm" onPress={() => void testGroupNodes(popoverGroup())} />
          </View>
          <Scroll class="flex-1 p-2">
            <View class="gap-1">
              <Each
                of={snapshot().groups.find((g) => g.name === popoverGroup())?.all ?? []}
                key={(name) => name}
              >
                {(nodeName) => {
                  const grp = () => snapshot().groups.find((g) => g.name === popoverGroup());
                  const sel = () => grp()?.now === nodeName();
                  const delay = () => snapshot().proxies.find((p) => p.name === nodeName())?.delay_ms ?? null;
                  return (
                    <Button
                      onPress={() => void switchProxyNode(popoverGroup(), nodeName())}
                      class={`flex-row items-center justify-between rounded-lg px-2.5 py-2 ${
                        sel() ? "bg-[#6C4DFF]/15" : "hover:bg-zinc-900/5 dark:hover:bg-white/6"
                      }`}
                    >
                      <Text
                        class={`flex-1 text-[12px] ${
                          sel() ? "font-semibold text-[#6C4DFF] dark:text-[#A491FF]" : "text-zinc-800 dark:text-zinc-200"
                        }`}
                        style={{ numberOfLines: 1 }}
                      >
                        {nodeName()}
                      </Text>
                      <DelayPill ms={delay()} />
                    </Button>
                  );
                }}
              </Each>
            </View>
          </Scroll>
        </View>
      </If>

      {/* Profiles Drill-down */}
      <If when={popoverRoute() === "profiles"}>
        <View class="flex-1">
          <View class="flex-row items-center justify-between border-b border-zinc-900/8 px-3 py-2.5 dark:border-white/8">
            <Btn label={t("common.back")} size="sm" onPress={() => popoverRoute.set("home")} />
            <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">{t("nav.profiles")}</Text>
            <View class="w-10" />
          </View>
          <Scroll class="flex-1 p-2.5">
            <View class="gap-2">
              <Each of={snapshot().profiles} key={(p) => p.id}>
                {(prof) => {
                  const active = () => prof().id === snapshot().active_profile_id;
                  return (
                    <Button
                      onPress={() => void activateProfile(prof().id)}
                      class={`rounded-xl border p-2.5 ${
                        active()
                          ? "border-[#6C4DFF] bg-[#6C4DFF]/10"
                          : "border-zinc-900/10 bg-zinc-100/80 dark:border-white/10 dark:bg-[#1B1E28]"
                      }`}
                    >
                      <View class="flex-row items-center justify-between">
                        <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">
                          {prof().name}
                        </Text>
                        <If when={active()}>
                          <Pill label="Active" tone="accent" />
                        </If>
                      </View>
                      <Text class="mt-1 text-[11px] text-zinc-500 dark:text-zinc-400">
                        {`${prof().node_count} nodes · ${prof().updated_at}`}
                      </Text>
                    </Button>
                  );
                }}
              </Each>
            </View>
          </Scroll>
        </View>
      </If>

      {/* CDN Drill-down */}
      <If when={popoverRoute() === "cdn"}>
        <View class="flex-1">
          <View class="flex-row items-center justify-between border-b border-zinc-900/8 px-3 py-2.5 dark:border-white/8">
            <Btn label={t("common.back")} size="sm" onPress={() => popoverRoute.set("home")} />
            <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">{t("nav.cdn")}</Text>
            <Btn label="Probe" size="sm" onPress={() => void probeCdnPool(null)} />
          </View>
          <Scroll class="flex-1 p-2">
            <View class="gap-1">
              <Each of={preferredHosts().slice(0, 8)} key={(h) => h.host}>
                {(host) => (
                  <Button
                    onPress={() => void applyCdnHost(host().host)}
                    class="flex-row items-center justify-between rounded-lg px-2.5 py-2 hover:bg-zinc-900/5 dark:hover:bg-white/6"
                  >
                    <Text class="text-[12px] font-medium text-zinc-900 dark:text-zinc-100">{host().host}</Text>
                    <DelayPill ms={host().latency_ms} />
                  </Button>
                )}
              </Each>
            </View>
          </Scroll>
        </View>
      </If>

      {/* Core Drill-down */}
      <If when={popoverRoute() === "core"}>
        <View class="flex-1">
          <View class="flex-row items-center justify-between border-b border-zinc-900/8 px-3 py-2.5 dark:border-white/8">
            <Btn label={t("common.back")} size="sm" onPress={() => popoverRoute.set("home")} />
            <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">Core</Text>
            <View class="w-10" />
          </View>
          <View class="gap-2.5 p-3.5">
            <View class="flex-row justify-between">
              <Text class="text-xs text-zinc-500">Version</Text>
              <Text class="text-xs font-semibold text-zinc-900 dark:text-zinc-100">{snapshot().core_version}</Text>
            </View>
            <View class="flex-row justify-between">
              <Text class="text-xs text-zinc-500">Listen</Text>
              <Text class="text-xs font-semibold text-zinc-900 dark:text-zinc-100">{snapshot().listen_addr}</Text>
            </View>
            <View class="flex-row justify-between">
              <Text class="text-xs text-zinc-500">Connections</Text>
              <Text class="text-xs font-semibold text-zinc-900 dark:text-zinc-100">
                {String(snapshot().active_connections)}
              </Text>
            </View>
            <Btn
              label={snapshot().running ? t("common.stop") : t("common.start")}
              variant={snapshot().running ? "danger" : "primary"}
              onPress={() => void toggleCoreRunning()}
            />
          </View>
        </View>
      </If>
    </View>
  );
}
