import { effect, Scroll, signal, Text, View } from "nsh";
import { Input } from "nsh/base";
import { t } from "nsh/i18n";
import { HiclashCore } from "hiclash-native";
import {
  appearancePref,
  applyReadyUpdate,
  appUpdate,
  appUpdateReady,
  checkAllUpdates,
  currentLang,
  downloadAndPrepareUpdate,
  getVersionSummary,
  launchAtLogin,
  notify,
  packageReady,
  packageUpdate,
  refreshSnapshot,
  snapshot,
  switchAppearance,
  switchLanguage,
  toggleLaunchAtLogin,
  updateBusy,
  updateChannel,
  updateProgress,
  updateStatusMsg,
} from "../store/appStore";
import { Btn, Card, PageHeader, Pill, ProgressBar, Segmented, SwitchRow } from "../ui/primitives";

const portInput = signal("7890");
let syncedPortOnce = false;

export function SettingsPage() {
  effect(() => {
    const addr = snapshot().listen_addr;
    if (!syncedPortOnce && addr.includes(":")) {
      const p = addr.split(":").pop();
      if (p) {
        portInput.set(p);
        syncedPortOnce = true;
      }
    }
  });
  return (
    <Scroll class="flex-1">
      <View class="gap-3.5 px-6 pb-6">
        <PageHeader
          title={t("nav.settings")}
          subtitle={`com.fimzen.hiclash · ${getVersionSummary()}`}
          right={
            <Btn
              label="Open Config Dir"
              onPress={() => void HiclashCore.openConfigDir().catch((e) => notify(String(e)))}
            />
          }
        />

        {/* Dual-Layer Updater Card (OTA .nshpkg/.nshpatch + App Binary zstd diff) */}
        <Card class="gap-3 border-[#6C4DFF]/30 bg-[#6C4DFF]/8 dark:border-[#8E75FF]/35 dark:bg-[#8E75FF]/12">
          <View class="flex-row items-center justify-between gap-2">
            <View class="flex-row items-center gap-2">
              <Text class="text-sm font-bold text-zinc-900 dark:text-zinc-100">Dual-Layer Updater</Text>
              <Pill label="Ed25519 Signed" tone="accent" />
            </View>
            <View class="w-48">
              <Segmented
                items={[
                  { id: "stable", label: "Stable" },
                  { id: "beta", label: "Beta" },
                  { id: "canary", label: "Canary" },
                ]}
                value={updateChannel()}
                onSelect={(ch) => updateChannel.set(ch as "stable" | "beta" | "canary")}
              />
            </View>
          </View>

          <Text class="text-xs text-zinc-600 dark:text-zinc-300">
            {updateStatusMsg() || "OTA TSX patches (.nshpatch) & full binary zstd deltas supported via nsh/updater."}
          </Text>

          <If when={updateBusy() && updateProgress() > 0}>
            <ProgressBar percent={Math.round(updateProgress() * 100)} />
          </If>

          <View class="flex-row flex-wrap gap-2">
            <Btn
              label={updateBusy() ? "Checking..." : "Check for Updates"}
              disabled={updateBusy()}
              onPress={() => void checkAllUpdates(false)}
            />
            <If when={(Boolean(packageUpdate()) || Boolean(appUpdate())) && !packageReady() && !appUpdateReady()}>
              <Btn
                label={packageUpdate() ? "Download OTA Patch" : "Download Update"}
                variant="primary"
                disabled={updateBusy()}
                onPress={() => void downloadAndPrepareUpdate()}
              />
            </If>
            <If when={packageReady() || appUpdateReady()}>
              <Btn
                label="Install & Restart"
                variant="primary"
                onPress={() => void applyReadyUpdate(false)}
              />
              <If when={appUpdateReady()}>
                <Btn label="Install on Quit" onPress={() => void applyReadyUpdate(true)} />
              </If>
            </If>
          </View>
        </Card>

        {/* System & Port Settings */}
        <View class="flex-row gap-3">
          <Card class="flex-1 gap-3">
            <Text class="text-xs font-semibold text-zinc-900 dark:text-zinc-100">System & Network</Text>
            <SwitchRow
              title={t("common.launch_login")}
              subtitle="Start automatically when signing in"
              checked={launchAtLogin()}
              onChange={() => void toggleLaunchAtLogin()}
            />
            <View class="flex-row items-center justify-between gap-2 rounded-xl border border-zinc-900/8 bg-white px-3 py-2 dark:border-white/8 dark:bg-[#14161D]">
              <View class="gap-0.5">
                <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">{t("common.mixed_port")}</Text>
                <Text class="text-[11px] text-zinc-500 dark:text-zinc-400">{`Current: ${snapshot().listen_addr}`}</Text>
              </View>
              <View class="flex-row items-center gap-1.5">
                <Input
                  value={portInput()}
                  onChange={(e) => portInput.set(e.value)}
                  class="h-7 w-20 rounded-lg border border-zinc-900/12 bg-zinc-50 px-2 text-xs dark:border-white/12 dark:bg-[#1B1E28]"
                />
                <Btn
                  label={t("common.apply")}
                  size="sm"
                  onPress={() => {
                    const p = Number(portInput());
                    if (!Number.isInteger(p) || p < 1 || p > 65535) return notify("Invalid port");
                    void HiclashCore.setMixedPort(p)
                      .then((addr) => {
                        notify(`Mixed port -> ${addr}`);
                        return refreshSnapshot();
                      })
                      .catch((e) => notify(String(e)));
                  }}
                />
              </View>
            </View>
          </Card>

          <Card class="flex-1 gap-3">
            <Text class="text-xs font-semibold text-zinc-900 dark:text-zinc-100">Preferences</Text>
            <View class="flex-row items-center justify-between rounded-xl border border-zinc-900/8 bg-white px-3 py-2.5 dark:border-white/8 dark:bg-[#14161D]">
              <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">Appearance</Text>
              <View class="w-44">
                <Segmented
                  items={[
                    { id: "system", label: "Auto" },
                    { id: "light", label: "Light" },
                    { id: "dark", label: "Dark" },
                  ]}
                  value={appearancePref()}
                  onSelect={(p) => switchAppearance(p as "system" | "light" | "dark")}
                />
              </View>
            </View>
            <View class="flex-row items-center justify-between rounded-xl border border-zinc-900/8 bg-white px-3 py-2.5 dark:border-white/8 dark:bg-[#14161D]">
              <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">Language</Text>
              <View class="w-36">
                <Segmented
                  items={[
                    { id: "zh-CN", label: "中文" },
                    { id: "en", label: "EN" },
                  ]}
                  value={currentLang()}
                  onSelect={(l) => switchLanguage(l as "zh-CN" | "en")}
                />
              </View>
            </View>
            <View class="flex-row items-center justify-between rounded-xl border border-zinc-900/8 bg-white px-3 py-2.5 dark:border-white/8 dark:bg-[#14161D]">
              <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">Traffic Counter</Text>
              <Btn
                label="Reset"
                size="sm"
                onPress={() => {
                  HiclashCore.resetTrafficStats();
                  void refreshSnapshot();
                }}
              />
            </View>
          </Card>
        </View>
      </View>
    </Scroll>
  );
}
