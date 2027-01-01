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
import {
  Btn,
  DelayPill,
  IconBtn,
  INTERACTIVE_TRANSITION,
  Segmented,
  SQUIRCLE,
  SwitchRow,
  TABULAR_NUMS,
} from "../ui/primitives";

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
      class="w-[296px] overflow-hidden rounded-[14px] border border-zinc-900/12 bg-white/62 dark:border-white/14 dark:bg-[#141720]/84"
      style={SQUIRCLE}
    >
      <If when={popoverRoute() === "home"}>
        <View>
          {/* Compact Hero Header */}
          <View class="flex-row items-center justify-between border-b border-zinc-900/7 px-3.5 py-2.5 dark:border-white/9">
            <Button
              onPress={() => popoverRoute.set("core")}
              class="flex-1 flex-row items-center gap-2.5 rounded-lg py-0.5 active:opacity-80"
            >
              <Image
                src={brandIcon}
                class="h-8 w-8 rounded-[9px]"
                style={[SQUIRCLE, { opacity: snapshot().running ? 1 : 0.55 }]}
              />
              <View class="gap-0.5">
                <Text
                  class="text-[13.5px] font-bold text-zinc-900 dark:text-zinc-100"
                  style={{ letterSpacing: -0.25 }}
                >
                  hiclash
                </Text>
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
                  <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400">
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
          <View class="flex-row items-center justify-between border-b border-zinc-900/7 px-3.5 py-2 dark:border-white/9">
            <View class="gap-0.5">
              <View class="flex-row items-center gap-2">
                <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400">{t("common.mixed_port")}</Text>
                <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100" style={TABULAR_NUMS}>
                  {snapshot().listen_addr}
                </Text>
              </View>
              <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400" style={TABULAR_NUMS}>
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
          <View class="gap-2 border-b border-zinc-900/7 px-3.5 py-2.5 dark:border-white/9">
            <Segmented
              items={[
                { id: "rule", label: t("mode.rule") },
                { id: "global", label: t("mode.global") },
                { id: "direct", label: t("mode.direct") },
              ]}
              value={snapshot().mode}
              onSelect={(m) => void setRoutingMode(m)}
            />
            <View class="pt-0.5">
              <SwitchRow
                compact
                title={t("status.sys_proxy")}
                checked={snapshot().system_proxy}
                green
                onChange={() => void toggleSystemProxy()}
              />
              <SwitchRow
                compact
                divider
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
          <View class="border-b border-zinc-900/7 px-1.5 py-1 dark:border-white/9">
            <Each of={snapshot().groups.slice(0, 4)} key={(g) => g.name}>
              {(grp) => (
                <Button
                  onPress={() => {
                    popoverGroup.set(grp().name);
                    popoverRoute.set("group");
                  }}
                  class="flex-row items-center justify-between rounded-lg px-2 py-1.5 hover:bg-zinc-900/6 dark:hover:bg-white/10"
                  style={[SQUIRCLE, INTERACTIVE_TRANSITION]}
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
          <View class="border-b border-zinc-900/7 px-1.5 py-1 dark:border-white/9">
            <Button
              onPress={() => popoverRoute.set("profiles")}
              class="flex-row items-center justify-between rounded-lg px-2 py-1.5 hover:bg-zinc-900/6 dark:hover:bg-white/10"
              style={[SQUIRCLE, INTERACTIVE_TRANSITION]}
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
                  {activeProfile()?.name ?? t("common.default")}
                </Text>
                <Icon name="chevron-right" size={12} tone="muted" />
              </View>
            </Button>

            <Button
              onPress={() => popoverRoute.set("cdn")}
              class="flex-row items-center justify-between rounded-lg px-2 py-1.5 hover:bg-zinc-900/6 dark:hover:bg-white/10"
              style={[SQUIRCLE, INTERACTIVE_TRANSITION]}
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
              class="flex-row items-center justify-between border-b border-[#6C4DFF]/15 bg-[#6C4DFF]/10 px-3.5 py-2 hover:bg-[#6C4DFF]/15"
              style={INTERACTIVE_TRANSITION}
            >
              <Text class="text-[11.5px] font-semibold text-[#6C4DFF] dark:text-[#A491FF]" style={TABULAR_NUMS}>
                {t("tray.ota_ready", { version: packageUpdate()?.version ?? "" })}
              </Text>
              <Text class="text-[11.5px] font-semibold text-[#6C4DFF] dark:text-[#A491FF]">{t("tray.upgrade")}</Text>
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
          <View class="flex-row items-center justify-between border-b border-zinc-900/7 px-2.5 py-2 dark:border-white/9">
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
                      class={`flex-row items-center justify-between rounded-lg px-2.5 py-1.5 ${
                        sel() ? "bg-[#6C4DFF]/14" : "hover:bg-zinc-900/6 dark:hover:bg-white/10"
                      }`}
                      style={[SQUIRCLE, INTERACTIVE_TRANSITION]}
                    >
                      <Text
                        class={`flex-1 text-[12.5px] ${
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
          <View class="flex-row items-center justify-between border-b border-zinc-900/7 px-2.5 py-2 dark:border-white/9">
            <Btn label={t("common.back")} icon="chevron-left" variant="ghost" size="sm" onPress={() => popoverRoute.set("home")} />
            <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">{t("nav.profiles")}</Text>
            <View class="w-10" />
          </View>
          <Scroll class="max-h-72 p-1.5">
            <View class="gap-1">
              <Each of={snapshot().profiles} key={(p) => p.id}>
                {(prof) => {
                  const active = () => prof().id === snapshot().active_profile_id;
                  return (
                    <Button
                      onPress={() => void activateProfile(prof().id)}
                      class={`rounded-xl px-3 py-2 ${
                        active()
                          ? "bg-[#6C4DFF]/12 dark:bg-[#8E75FF]/18"
                          : "hover:bg-zinc-900/6 dark:hover:bg-white/8"
                      }`}
                      style={[SQUIRCLE, INTERACTIVE_TRANSITION]}
                    >
                      <View class="flex-row items-center justify-between">
                        <Text
                          class={`text-[12.5px] font-semibold ${
                            active() ? "text-[#6C4DFF] dark:text-[#A491FF]" : "text-zinc-900 dark:text-zinc-100"
                          }`}
                        >
                          {prof().name}
                        </Text>
                        <If when={active()}>
                          <View class="h-1.5 w-1.5 rounded-full bg-[#6C4DFF] dark:bg-[#A491FF]" />
                        </If>
                      </View>
                      <Text class="mt-0.5 text-[11.5px] text-zinc-500 dark:text-zinc-400" style={TABULAR_NUMS}>
                        {t("tray.node_summary", { nodes: String(prof().node_count), updated: prof().updated_at })}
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
          <View class="flex-row items-center justify-between border-b border-zinc-900/7 px-2.5 py-2 dark:border-white/9">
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
                    style={[SQUIRCLE, INTERACTIVE_TRANSITION]}
                  >
                    <Text class="text-[12.5px] font-medium text-zinc-900 dark:text-zinc-100" style={TABULAR_NUMS}>
                      {host().host}
                    </Text>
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
          <View class="flex-row items-center justify-between border-b border-zinc-900/7 px-2.5 py-2 dark:border-white/9">
            <Btn label={t("common.back")} icon="chevron-left" variant="ghost" size="sm" onPress={() => popoverRoute.set("home")} />
            <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">{t("tray.core_title")}</Text>
            <View class="w-10" />
          </View>
          <View class="gap-2.5 p-3.5">
            <View class="flex-row justify-between">
              <Text class="text-[12px] text-zinc-500 dark:text-zinc-400">{t("tray.core_version")}</Text>
              <Text class="text-[12px] font-semibold text-zinc-900 dark:text-zinc-100" style={TABULAR_NUMS}>
                {snapshot().core_version}
              </Text>
            </View>
            <View class="flex-row justify-between">
              <Text class="text-[12px] text-zinc-500 dark:text-zinc-400">{t("tray.core_listen")}</Text>
              <Text class="text-[12px] font-semibold text-zinc-900 dark:text-zinc-100" style={TABULAR_NUMS}>
                {snapshot().listen_addr}
              </Text>
            </View>
            <View class="flex-row justify-between">
              <Text class="text-[12px] text-zinc-500 dark:text-zinc-400">{t("tray.core_connections")}</Text>
              <Text class="text-[12px] font-semibold text-zinc-900 dark:text-zinc-100" style={TABULAR_NUMS}>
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
