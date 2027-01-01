import { Scroll, signal, Text, View } from "nsh";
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
import {
  Btn,
  Card,
  PageHeader,
  ProgressBar,
  Segmented,
  SQUIRCLE,
  SwitchRow,
  TABULAR_NUMS,
} from "../ui/primitives";

const portDraft = signal<string | null>(null);
const currentPort = () => portDraft() ?? (snapshot().listen_addr.split(":").pop() || "7890");

export function SettingsPage() {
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
        <Card class="gap-3 border-[#6C4DFF]/25 bg-[#6C4DFF]/6 dark:border-[#8E75FF]/30 dark:bg-[#8E75FF]/10">
          <View class="flex-row items-center justify-between gap-2">
            <View class="flex-row items-baseline gap-2.5">
              <Text class="text-[13.5px] font-bold text-zinc-900 dark:text-zinc-100">Dual-Layer Updater</Text>
              <Text class="text-[11.5px] font-medium text-[#6C4DFF] dark:text-[#A491FF]">Ed25519 Signed</Text>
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

          <Text class="text-[12px] text-zinc-600 dark:text-zinc-300" style={TABULAR_NUMS}>
            {updateStatusMsg() || "Automatic binary deltas and UI patch updates."}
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

        {/* System & Preferences (hairline-divided rows, zero nested card cages) */}
        <View class="flex-row gap-3.5">
          <Card class="flex-1 gap-1">
            <Text class="mb-1 text-[13px] font-semibold text-zinc-900 dark:text-zinc-100">System & Network</Text>
            <SwitchRow
              title={t("common.launch_login")}
              subtitle="Start automatically when signing in"
              checked={launchAtLogin()}
              onChange={() => void toggleLaunchAtLogin()}
            />
            <View class="flex-row items-center justify-between gap-2 border-t border-zinc-900/6 py-2.5 dark:border-white/7">
              <View class="gap-0.5">
                <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">
                  {t("common.mixed_port")}
                </Text>
                <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400" style={TABULAR_NUMS}>
                  {`Current: ${snapshot().listen_addr}`}
                </Text>
              </View>
              <View class="flex-row items-center gap-1.5">
                <Input
                  value={currentPort()}
                  onChange={(e) => portDraft.set(e.value)}
                  class="h-7 w-20 rounded-lg border border-zinc-900/12 bg-white px-2 text-[12px] dark:border-white/12 dark:bg-[#11131A]"
                  style={[SQUIRCLE, TABULAR_NUMS]}
                />
                <Btn
                  label={t("common.apply")}
                  size="sm"
                  onPress={() => {
                    const p = Number(currentPort());
                    if (!Number.isInteger(p) || p < 1 || p > 65535) return notify("Invalid port");
                    void HiclashCore.setMixedPort(p)
                      .then((addr) => {
                        portDraft.set(null);
                        notify(`Mixed port -> ${addr}`);
                        return refreshSnapshot();
                      })
                      .catch((e) => notify(String(e)));
                  }}
                />
              </View>
            </View>
          </Card>

          <Card class="flex-1 gap-1">
            <Text class="mb-1 text-[13px] font-semibold text-zinc-900 dark:text-zinc-100">Preferences</Text>
            <View class="flex-row items-center justify-between py-2">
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
            <View class="flex-row items-center justify-between border-t border-zinc-900/6 py-2 dark:border-white/7">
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
            <View class="flex-row items-center justify-between border-t border-zinc-900/6 py-2.5 dark:border-white/7">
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
