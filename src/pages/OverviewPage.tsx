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
import { Btn, Card, Pill, ProgressBar, Segmented, SwitchRow } from "../ui/primitives";

export function OverviewPage() {
  const quotaPct = () => {
    const p = activeProfile();
    if (!p || !p.total_quota || p.total_quota <= 0) return 0;
    const used = (p.upload_used ?? 0) + (p.download_used ?? 0);
    return Math.min(100, Math.round((used / p.total_quota) * 100));
  };

  return (
    <Scroll class="flex-1">
      <View class="gap-3.5 px-6 pb-6">
        {/* Hero Status Card */}
        <View class="flex-row items-center justify-between gap-4 rounded-2xl border border-zinc-900/10 bg-zinc-100/90 p-4 dark:border-white/10 dark:bg-[#1B1E28]">
          <View class="flex-1 flex-row items-center gap-3.5">
            <Image
              src={brandIcon}
              class="h-12 w-12 rounded-2xl"
              style={{ opacity: snapshot().running ? 1 : 0.6 }}
            />
            <View class="flex-1 gap-1">
              <View class="flex-row items-center gap-2">
                <Text class="text-base font-bold text-zinc-900 dark:text-zinc-100">
                  {snapshot().running ? t("status.running") : t("status.stopped")}
                </Text>
                <Pill
                  label={snapshot().tun_enabled ? "TUN" : snapshot().mode.toUpperCase()}
                  tone={snapshot().running ? (snapshot().tun_enabled ? "accent" : "green") : "neutral"}
                />
                <If when={Boolean(packageUpdate())}>
                  <Pill label={`OTA v${packageUpdate()?.version ?? ""}`} tone="accent" />
                </If>
              </View>
              <Text class="text-xs text-zinc-500 dark:text-zinc-400">
                {`${snapshot().listen_addr} · Uptime ${formatUptime(snapshot().uptime_secs)} · ${snapshot().groups[0]?.now ?? "DIRECT"}`}
              </Text>
            </View>
          </View>
          <View class="flex-row items-center gap-2">
            <Btn
              label={t("common.copy_env")}
              icon={copiedEnv() ? "check" : "copy"}
              onPress={() => void copyProxyEnvCmd()}
            />
            <Btn
              label={snapshot().running ? t("common.stop") : t("common.start")}
              icon="power"
              variant={snapshot().running ? "default" : "primary"}
              onPress={() => void toggleCoreRunning()}
            />
          </View>
        </View>

        <If when={Boolean(snapshot().last_error)}>
          <View class="rounded-xl border border-amber-500/30 bg-amber-500/10 px-3.5 py-2.5">
            <Text class="text-xs font-medium text-amber-600 dark:text-amber-300">
              {snapshot().last_error ?? ""}
            </Text>
          </View>
        </If>

        {/* Traffic + Quick Controls */}
        <View class="flex-row gap-3">
          <Card class="flex-1 gap-3">
            <View class="flex-row items-center justify-between">
              <Text class="text-[13px] font-semibold text-zinc-900 dark:text-zinc-100">{t("common.traffic")}</Text>
              <Text class="text-[11px] text-zinc-500 dark:text-zinc-400">
                {`Total ↑ ${formatBytes(snapshot().upload_total)} · ↓ ${formatBytes(snapshot().download_total)}`}
              </Text>
            </View>
            <View class="flex-row gap-4 pt-1">
              <View class="flex-1 gap-1 rounded-xl bg-white p-3 dark:bg-[#14161D]">
                <Text class="text-[11px] text-zinc-500 dark:text-zinc-400">Download</Text>
                <Text class="text-lg font-bold text-[#6C4DFF] dark:text-[#A491FF]">
                  {formatSpeed(snapshot().download_speed)}
                </Text>
              </View>
              <View class="flex-1 gap-1 rounded-xl bg-white p-3 dark:bg-[#14161D]">
                <Text class="text-[11px] text-zinc-500 dark:text-zinc-400">Upload</Text>
                <Text class="text-lg font-bold text-emerald-500">
                  {formatSpeed(snapshot().upload_speed)}
                </Text>
              </View>
            </View>
            <View class="flex-row items-center justify-between pt-1">
              <Text class="text-[11px] text-zinc-500 dark:text-zinc-400">Active Connections</Text>
              <Pill label={String(snapshot().active_connections)} tone="neutral" />
            </View>
          </Card>

          <Card class="flex-1 gap-2.5">
            <View class="flex-row items-center justify-between">
              <Text class="text-[13px] font-semibold text-zinc-900 dark:text-zinc-100">Quick Controls</Text>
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
              subtitle={`HTTP/SOCKS5 → ${snapshot().listen_addr}`}
              checked={snapshot().system_proxy}
              green
              onChange={() => void toggleSystemProxy()}
            />
            <SwitchRow
              title={t("status.tun")}
              subtitle={snapshot().tun_device ?? "Virtual NIC routing"}
              checked={snapshot().tun_enabled}
              onChange={() => void toggleTunMode()}
            />
            <SwitchRow
              title={t("common.allow_lan")}
              checked={snapshot().allow_lan}
              onChange={() => void toggleAllowLan()}
            />
          </Card>
        </View>

        {/* Bottom 3 Summary Cards */}
        <View class="flex-row gap-3">
          <Card class="flex-1 gap-2">
            <View class="flex-row items-center justify-between">
              <Text class="text-xs font-semibold text-zinc-900 dark:text-zinc-100">{t("nav.profiles")}</Text>
              <Btn label="Manage" size="sm" onPress={() => activePage.set("profiles")} />
            </View>
            <Text class="text-sm font-bold text-zinc-900 dark:text-zinc-100" style={{ numberOfLines: 1 }}>
              {activeProfile()?.name ?? "Default"}
            </Text>
            <Text class="text-[11px] text-zinc-500 dark:text-zinc-400">
              {`${activeProfile()?.node_count ?? 0} nodes · ${activeProfile()?.rule_count ?? 0} rules`}
            </Text>
            <ProgressBar percent={quotaPct()} />
          </Card>

          <Card class="flex-1 gap-2">
            <View class="flex-row items-center justify-between">
              <Text class="text-xs font-semibold text-zinc-900 dark:text-zinc-100">{t("nav.cdn")}</Text>
              <Btn label="Probe" size="sm" onPress={() => activePage.set("cdn")} />
            </View>
            <Text class="text-sm font-bold text-zinc-900 dark:text-zinc-100" style={{ numberOfLines: 1 }}>
              {cdnState().applied_host ?? "Not Applied"}
            </Text>
            <Text class="text-[11px] text-zinc-500 dark:text-zinc-400">
              {`${cdnState().eligible_nodes.length} eligible CDN nodes · ${cdnState().expanded_count} expanded`}
            </Text>
          </Card>

          <Card class="flex-1 gap-2">
            <View class="flex-row items-center justify-between">
              <Text class="text-xs font-semibold text-zinc-900 dark:text-zinc-100">{t("nav.proxies")}</Text>
              <Btn label="Switch" size="sm" onPress={() => activePage.set("proxies")} />
            </View>
            <Each of={snapshot().groups.slice(0, 3)} key={(g) => g.name}>
              {(grp) => (
                <View class="flex-row items-center justify-between">
                  <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400">{grp().name}</Text>
                  <Text class="max-w-28 text-[11.5px] font-semibold text-zinc-900 dark:text-zinc-100" style={{ numberOfLines: 1 }}>
                    {grp().now}
                  </Text>
                </View>
              )}
            </Each>
          </Card>
        </View>
      </View>
    </Scroll>
  );
}
