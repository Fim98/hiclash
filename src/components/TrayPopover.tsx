import { Image, Scroll, Text, View } from "nsh";
import { Button } from "nsh/base";
import { Application, currentWindow, Window } from "nsh/desktop";
import { t } from "nsh/i18n";
import brandIcon from "../../assets/icon.png";
import {
  activateProfile,
  activePage,
  activeProfile,
  applyCdnHost,
  copiedEnv,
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
import { Icon } from "../ui/icons";
import { Btn, DelayPill, IconBtn, Pill, Segmented, SwitchRow } from "../ui/primitives";

export function TrayPopover() {
  const popupWin = currentWindow();

  const openMain = (page?: "overview" | "settings") => {
    if (page) activePage.set(page);
    Window.get("main")?.focus();
    popupWin.close();
  };

  return (
    <View
      macos={{ backdrop: { material: "popover", blending: "behindWindow", state: "active" } }}
      class="w-[296px] overflow-hidden rounded-[14px] border border-zinc-900/12 bg-white/76 dark:border-white/15 dark:bg-[#1C1F2A]/82"
    >
      <If when={popoverRoute() === "home"}>
        <View>
          {/* Compact Hero Header */}
          <View class="flex-row items-center justify-between border-b border-zinc-900/8 px-3.5 py-2.5 dark:border-white/10">
            <Button
              onPress={() => popoverRoute.set("core")}
              class="flex-1 flex-row items-center gap-2.5 rounded-lg py-0.5 active:opacity-80"
            >
              <Image
                src={brandIcon}
                class="h-9 w-9 rounded-[10px]"
                style={{ opacity: snapshot().running ? 1 : 0.55 }}
              />
              <View class="gap-0.5">
                <Text class="text-[13.5px] font-semibold text-zinc-900 dark:text-zinc-100">hiclash</Text>
                <View class="flex-row items-center gap-1.5">
                  <View
                    class={`h-1.5 w-1.5 rounded-full ${
                      !snapshot().running
                        ? "bg-zinc-400"
                        : snapshot().tun_enabled
                        ? "bg-[#6C4DFF]"
                        : "bg-emerald-500"
                    }`}
                  />
                  <Text class="text-[11px] text-zinc-500 dark:text-zinc-400">
                    {snapshot().running ? t("status.running") : t("status.stopped")}
                  </Text>
                </View>
              </View>
            </Button>

            <Btn
              label={t("common.main_window")}
              icon="window"
              variant="ghost"
              size="sm"
              onPress={() => openMain("overview")}
            />
          </View>

          {/* Port & Live Speed + Copy Icon */}
          <View class="flex-row items-center justify-between border-b border-zinc-900/8 px-3.5 py-2 dark:border-white/10">
            <View class="gap-0.5">
              <View class="flex-row items-center gap-2">
                <Text class="text-[11px] text-zinc-500 dark:text-zinc-400">{t("common.mixed_port")}</Text>
                <Text class="text-[12px] font-semibold text-zinc-900 dark:text-zinc-100">
                  {snapshot().listen_addr}
                </Text>
              </View>
              <Text class="text-[11px] text-zinc-500 dark:text-zinc-400">
                {`↑ ${formatSpeed(snapshot().upload_speed)} · ↓ ${formatSpeed(snapshot().download_speed)}`}
              </Text>
            </View>
            <IconBtn
              icon={copiedEnv() ? "check" : "copy"}
              active={copiedEnv()}
              accessibilityLabel={t("common.copy_env")}
              onPress={() => void copyProxyEnvCmd()}
            />
          </View>

          {/* Mode Segmented + Borderless Control Rows */}
          <View class="gap-2 border-b border-zinc-900/8 px-3.5 py-2.5 dark:border-white/10">
            <Segmented
              items={[
                { id: "rule", label: t("mode.rule") },
                { id: "global", label: t("mode.global") },
                { id: "direct", label: t("mode.direct") },
              ]}
              value={snapshot().mode}
              onSelect={(m) => void setRoutingMode(m)}
            />
            <View class="gap-0.5 pt-0.5">
              <SwitchRow
                compact
                title={t("status.sys_proxy")}
                checked={snapshot().system_proxy}
                green
                onChange={() => void toggleSystemProxy()}
              />
              <SwitchRow
                compact
                title={
                  snapshot().tun_device
                    ? `${t("status.tun")} · ${snapshot().tun_device}`
                    : t("status.tun")
                }
                checked={snapshot().tun_enabled}
                onChange={() => void toggleTunMode()}
              />
            </View>
          </View>

          {/* Proxy Groups */}
          <View class="border-b border-zinc-900/8 px-1.5 py-1 dark:border-white/10">
            <Each of={snapshot().groups.slice(0, 4)} key={(g) => g.name}>
              {(grp) => (
                <Button
                  onPress={() => {
                    popoverGroup.set(grp().name);
                    popoverRoute.set("group");
                  }}
                  class="flex-row items-center justify-between rounded-lg px-2 py-1.5 hover:bg-zinc-900/6 dark:hover:bg-white/10"
                >
                  <View class="flex-row items-center gap-2">
                    <Icon name="proxies" size={13} tone="muted" />
                    <Text class="text-[12.5px] font-medium text-zinc-900 dark:text-zinc-100">
                      {grp().name}
                    </Text>
                  </View>
                  <View class="flex-row items-center gap-1">
                    <Text
                      class="max-w-32 text-[11.5px] text-zinc-500 dark:text-zinc-400"
                      style={{ numberOfLines: 1 }}
                    >
                      {grp().now}
                    </Text>
                    <Icon name="chevron-right" size={12} tone="muted" />
                  </View>
                </Button>
              )}
            </Each>
          </View>

          {/* Quick Sub-routes */}
          <View class="border-b border-zinc-900/8 px-1.5 py-1 dark:border-white/10">
            <Button
              onPress={() => popoverRoute.set("profiles")}
              class="flex-row items-center justify-between rounded-lg px-2 py-1.5 hover:bg-zinc-900/6 dark:hover:bg-white/10"
            >
              <View class="flex-row items-center gap-2">
                <Icon name="profiles" size={13} tone="muted" />
                <Text class="text-[12.5px] text-zinc-900 dark:text-zinc-100">{t("nav.profiles")}</Text>
              </View>
              <View class="flex-row items-center gap-1">
                <Text
                  class="max-w-28 text-[11.5px] text-zinc-500 dark:text-zinc-400"
                  style={{ numberOfLines: 1 }}
                >
                  {activeProfile()?.name ?? "Default"}
                </Text>
                <Icon name="chevron-right" size={12} tone="muted" />
              </View>
            </Button>

            <Button
              onPress={() => popoverRoute.set("cdn")}
              class="flex-row items-center justify-between rounded-lg px-2 py-1.5 hover:bg-zinc-900/6 dark:hover:bg-white/10"
            >
              <View class="flex-row items-center gap-2">
                <Icon name="cdn" size={13} tone="muted" />
                <Text class="text-[12.5px] text-zinc-900 dark:text-zinc-100">{t("nav.cdn")}</Text>
              </View>
              <Icon name="chevron-right" size={12} tone="muted" />
            </Button>
          </View>

          {/* OTA Ready Banner */}
          <If when={Boolean(packageUpdate())}>
            <Button
              onPress={() => openMain("settings")}
              class="flex-row items-center justify-between border-b border-[#6C4DFF]/20 bg-[#6C4DFF]/10 px-3.5 py-2"
            >
              <Text class="text-[11.5px] font-semibold text-[#6C4DFF] dark:text-[#A491FF]">
                {`OTA v${packageUpdate()?.version ?? ""} Ready`}
              </Text>
              <Text class="text-[11px] font-semibold text-[#6C4DFF] dark:text-[#A491FF]">Upgrade →</Text>
            </Button>
          </If>

          {/* Compact Footer Actions */}
          <View class="flex-row items-center justify-between px-2 py-1.5">
            <Btn
              label={t("nav.settings")}
              icon="settings"
              variant="ghost"
              size="sm"
              onPress={() => openMain("settings")}
            />
            <Btn
              label={t("common.close")}
              icon="power"
              variant="ghost"
              size="sm"
              onPress={() => Application.quit()}
            />
          </View>
        </View>
      </If>

      {/* Group Drill-down */}
      <If when={popoverRoute() === "group"}>
        <View>
          <View class="flex-row items-center justify-between border-b border-zinc-900/8 px-2.5 py-2 dark:border-white/10">
            <Btn label={t("common.back")} icon="chevron-left" variant="ghost" size="sm" onPress={() => popoverRoute.set("home")} />
            <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">{popoverGroup()}</Text>
            <IconBtn icon="bolt" accessibilityLabel="Test" onPress={() => void testGroupNodes(popoverGroup())} />
          </View>
          <Scroll class="max-h-72 p-1.5">
            <View class="gap-0.5">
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
                      class={`flex-row items-center justify-between rounded-md px-2.5 py-1.5 ${
                        sel() ? "bg-[#6C4DFF]/15" : "hover:bg-zinc-900/6 dark:hover:bg-white/10"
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
        <View>
          <View class="flex-row items-center justify-between border-b border-zinc-900/8 px-2.5 py-2 dark:border-white/10">
            <Btn label={t("common.back")} icon="chevron-left" variant="ghost" size="sm" onPress={() => popoverRoute.set("home")} />
            <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">{t("nav.profiles")}</Text>
            <View class="w-10" />
          </View>
          <Scroll class="max-h-72 p-2">
            <View class="gap-1.5">
              <Each of={snapshot().profiles} key={(p) => p.id}>
                {(prof) => {
                  const active = () => prof().id === snapshot().active_profile_id;
                  return (
                    <Button
                      onPress={() => void activateProfile(prof().id)}
                      class={`rounded-xl border p-2.5 ${
                        active()
                          ? "border-[#6C4DFF] bg-[#6C4DFF]/10"
                          : "border-zinc-900/10 bg-zinc-100/70 dark:border-white/10 dark:bg-white/5"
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
        <View>
          <View class="flex-row items-center justify-between border-b border-zinc-900/8 px-2.5 py-2 dark:border-white/10">
            <Btn label={t("common.back")} icon="chevron-left" variant="ghost" size="sm" onPress={() => popoverRoute.set("home")} />
            <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">{t("nav.cdn")}</Text>
            <IconBtn icon="bolt" accessibilityLabel="Probe" onPress={() => void probeCdnPool(null)} />
          </View>
          <Scroll class="max-h-72 p-1.5">
            <View class="gap-0.5">
              <Each of={preferredHosts().slice(0, 8)} key={(h) => h.host}>
                {(host) => (
                  <Button
                    onPress={() => void applyCdnHost(host().host)}
                    class="flex-row items-center justify-between rounded-lg px-2.5 py-1.5 hover:bg-zinc-900/6 dark:hover:bg-white/10"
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
        <View>
          <View class="flex-row items-center justify-between border-b border-zinc-900/8 px-2.5 py-2 dark:border-white/10">
            <Btn label={t("common.back")} icon="chevron-left" variant="ghost" size="sm" onPress={() => popoverRoute.set("home")} />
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
              icon="power"
              variant={snapshot().running ? "danger" : "primary"}
              onPress={() => void toggleCoreRunning()}
            />
          </View>
        </View>
      </If>
    </View>
  );
}
