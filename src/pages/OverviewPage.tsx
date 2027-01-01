import { Image, Scroll, Text, View } from "nsh";
import { t } from "nsh/i18n";
import brandIcon from "../../assets/icon.png";
import {
  activePage,
  activeProfile,
  cdnState,
  copiedEnv,
  copyProxyEnvCmd,
  formatBytes,
  formatSpeed,
  formatUptime,
  packageUpdate,
  setRoutingMode,
  snapshot,
  toggleAllowLan,
  toggleCoreRunning,
  toggleSystemProxy,
  toggleTunMode,
} from "../store/appStore";
import {
  Btn,
  Card,
  IconBtn,
  ProgressBar,
  Segmented,
  SQUIRCLE,
  SwitchRow,
  TABULAR_NUMS,
} from "../ui/primitives";

export function OverviewPage() {
  const quotaPct = () => {
    const p = activeProfile();
    if (!p || !p.total_quota || p.total_quota <= 0) return 0;
    const used = (p.upload_used ?? 0) + (p.download_used ?? 0);
    return Math.min(100, Math.round((used / p.total_quota) * 100));
  };

  const modeLabel = () => {
    const m = snapshot().mode;
    return m === "global" ? t("mode.global") : m === "direct" ? t("mode.direct") : t("mode.rule");
  };

  return (
    <Scroll class="flex-1">
      <View class="gap-3.5 px-6 pb-6">
        {/* Hero Status Card */}
        <Card class="flex-row items-center justify-between gap-4">
          <View class="flex-1 flex-row items-center gap-3.5">
            <Image
              src={brandIcon}
              class="h-12 w-12 rounded-[14px]"
              style={[SQUIRCLE, { opacity: snapshot().running ? 1 : 0.55 }]}
            />
            <View class="flex-1 gap-1">
              <View class="flex-row items-center gap-2">
                <View
                  class={`h-2 w-2 rounded-full ${
                    !snapshot().running
                      ? "bg-zinc-400"
                      : snapshot().tun_enabled
                      ? "bg-[#6C4DFF]"
                      : "bg-emerald-500"
                  }`}
                />
                <Text
                  class="text-[16px] font-bold text-zinc-900 dark:text-zinc-100"
                  style={{ letterSpacing: -0.35 }}
                >
                  {snapshot().running ? t("status.running") : t("status.stopped")}
                </Text>
                <Text class="text-[12.5px] font-medium text-zinc-500 dark:text-zinc-400">
                  {snapshot().tun_enabled ? `· ${t("status.tun")}` : `· ${modeLabel()}`}
                </Text>
                <If when={Boolean(packageUpdate())}>
                  <Text
                    class="text-[12px] font-semibold text-[#6C4DFF] dark:text-[#A491FF]"
                    style={TABULAR_NUMS}
                  >
                    {`· ${t("overview.ota_available", { version: packageUpdate()?.version ?? "" })}`}
                  </Text>
                </If>
              </View>
              <Text class="text-[12px] text-zinc-500 dark:text-zinc-400" style={TABULAR_NUMS}>
                {`${snapshot().listen_addr} · ${t("overview.uptime", { time: formatUptime(snapshot().uptime_secs) })} · ${snapshot().groups[0]?.now ?? "DIRECT"}`}
              </Text>
            </View>
          </View>
          <View class="flex-row items-center gap-2">
            <IconBtn
              icon={copiedEnv() ? "check" : "copy"}
              active={copiedEnv()}
              accessibilityLabel={t("common.copy_env")}
              onPress={() => void copyProxyEnvCmd()}
            />
            <Btn
              label={snapshot().running ? t("common.stop") : t("common.start")}
              icon="power"
              variant={snapshot().running ? "default" : "primary"}
              onPress={() => void toggleCoreRunning()}
            />
          </View>
        </Card>

        <If when={Boolean(snapshot().last_error)}>
          <View
            class="rounded-xl border border-amber-500/25 bg-amber-500/10 px-3.5 py-2.5"
            style={SQUIRCLE}
          >
            <Text class="text-[12px] font-medium text-amber-700 dark:text-amber-300">
              {snapshot().last_error ?? ""}
            </Text>
          </View>
        </If>

        {/* Traffic + Quick Controls */}
        <View class="flex-row gap-3.5">
          <Card class="flex-1 justify-between gap-4">
            <View class="flex-row items-center justify-between">
              <Text class="text-[13px] font-semibold text-zinc-900 dark:text-zinc-100">
                {t("common.traffic")}
              </Text>
              <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400" style={TABULAR_NUMS}>
                {t("overview.total_traffic", {
                  up: formatBytes(snapshot().upload_total),
                  down: formatBytes(snapshot().download_total),
                })}
              </Text>
            </View>

            <View class="flex-row items-center py-1">
              <View class="flex-1 gap-1 pr-4">
                <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400">{t("overview.download")}</Text>
                <Text
                  class="text-[20px] font-bold text-[#6C4DFF] dark:text-[#A491FF]"
                  style={[TABULAR_NUMS, { letterSpacing: -0.4 }]}
                >
                  {formatSpeed(snapshot().download_speed)}
                </Text>
              </View>
              <View class="flex-1 gap-1 border-l border-zinc-900/7 pl-4 dark:border-white/8">
                <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400">{t("overview.upload")}</Text>
                <Text
                  class="text-[20px] font-bold text-emerald-600 dark:text-emerald-400"
                  style={[TABULAR_NUMS, { letterSpacing: -0.4 }]}
                >
                  {formatSpeed(snapshot().upload_speed)}
                </Text>
              </View>
            </View>

            <View class="flex-row items-center justify-between border-t border-zinc-900/6 pt-2.5 dark:border-white/7">
              <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400">{t("overview.active_connections")}</Text>
              <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100" style={TABULAR_NUMS}>
                {String(snapshot().active_connections)}
              </Text>
            </View>
          </Card>

          <Card class="flex-1 gap-2">
            <View class="mb-0.5 flex-row items-center justify-between">
              <Text class="text-[13px] font-semibold text-zinc-900 dark:text-zinc-100">{t("overview.quick_controls")}</Text>
              <View class="w-40">
                <Segmented
                  items={[
                    { id: "rule", label: t("mode.rule") },
                    { id: "global", label: t("mode.global") },
                    { id: "direct", label: t("mode.direct") },
                  ]}
                  value={snapshot().mode}
                  onSelect={(m) => void setRoutingMode(m)}
                />
              </View>
            </View>
            <SwitchRow
              title={t("status.sys_proxy")}
              subtitle={t("overview.sys_proxy_subtitle", { addr: snapshot().listen_addr })}
              checked={snapshot().system_proxy}
              green
              onChange={() => void toggleSystemProxy()}
            />
            <SwitchRow
              divider
              title={t("status.tun")}
              subtitle={snapshot().tun_device ?? t("overview.tun_subtitle")}
              checked={snapshot().tun_enabled}
              onChange={() => void toggleTunMode()}
            />
            <SwitchRow
              divider
              title={t("common.allow_lan")}
              checked={snapshot().allow_lan}
              onChange={() => void toggleAllowLan()}
            />
          </Card>
        </View>

        {/* Bottom 3 Summary Cards */}
        <View class="flex-row gap-3.5">
          <Card class="flex-1 gap-2">
            <View class="flex-row items-center justify-between">
              <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">
                {t("nav.profiles")}
              </Text>
              <Btn label={t("common.manage")} variant="ghost" size="sm" onPress={() => activePage.set("profiles")} />
            </View>
            <Text
              class="text-[13.5px] font-bold text-zinc-900 dark:text-zinc-100"
              style={{ numberOfLines: 1, letterSpacing: -0.2 }}
            >
              {activeProfile()?.name ?? t("common.default")}
            </Text>
            <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400" style={TABULAR_NUMS}>
              {t("overview.profile_summary", {
                nodes: String(activeProfile()?.node_count ?? 0),
                rules: String(activeProfile()?.rule_count ?? 0),
              })}
            </Text>
            <ProgressBar percent={quotaPct()} class="mt-0.5" />
          </Card>

          <Card class="flex-1 gap-2">
            <View class="flex-row items-center justify-between">
              <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">{t("nav.cdn")}</Text>
              <Btn label={t("common.probe")} variant="ghost" size="sm" onPress={() => activePage.set("cdn")} />
            </View>
            <Text
              class="text-[13.5px] font-bold text-zinc-900 dark:text-zinc-100"
              style={[TABULAR_NUMS, { numberOfLines: 1, letterSpacing: -0.2 }]}
            >
              {cdnState().applied_host ?? t("overview.cdn_not_applied")}
            </Text>
            <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400" style={TABULAR_NUMS}>
              {t("overview.cdn_summary", {
                nodes: String(cdnState().eligible_nodes.length),
                expanded: String(cdnState().expanded_count),
              })}
            </Text>
          </Card>

          <Card class="flex-1 gap-2">
            <View class="flex-row items-center justify-between">
              <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">
                {t("nav.proxies")}
              </Text>
              <Btn label={t("common.switch")} variant="ghost" size="sm" onPress={() => activePage.set("proxies")} />
            </View>
            <View class="gap-1.5">
              <Each of={snapshot().groups.slice(0, 3)} key={(g) => g.name}>
                {(grp) => (
                  <View class="flex-row items-center justify-between">
                    <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400">{grp().name}</Text>
                    <Text
                      class="max-w-28 text-[11.5px] font-semibold text-zinc-900 dark:text-zinc-100"
                      style={{ numberOfLines: 1 }}
                    >
                      {grp().now}
                    </Text>
                  </View>
                )}
              </Each>
            </View>
          </Card>
        </View>
      </View>
    </Scroll>
  );
}
