import { Clipboard, computed, openUrl, setColorScheme, signal } from "nsh";
import { Application } from "nsh/desktop";
import { setLocale, t } from "nsh/i18n";
import {
  checkForPackage,
  checkForUpdate,
  downloadPackage,
  downloadUpdate,
  installAndRestart,
  installOnQuit,
  restartToPackage,
  runningPackage,
  shellInfo,
  type AppUpdate,
  type PackageUpdate,
} from "nsh/updater";
import { HiclashCore } from "hiclash-native";
import {
  EMPTY_SNAPSHOT,
  type CdnOptimizeState,
  type CoreSnapshot,
  type PageId,
  type ParsedProxyNode,
  type PopoverRoute,
  type PreferredHostEntry,
} from "../types";

export const snapshot = signal<CoreSnapshot>(EMPTY_SNAPSHOT);
export const activePage = signal<PageId>("overview");
export const mainWindowOpen = signal<boolean>(false);
export const popoverRoute = signal<PopoverRoute>("home");
export const popoverGroup = signal<string>("");

export const selectedGroup = signal<string>("");
export const nodeSearch = signal<string>("");
export const nodeSort = signal<"default" | "delay">("default");
export const testingGroup = signal<boolean>(false);

export const customNodes = signal<ParsedProxyNode[]>([]);
export const preferredHosts = signal<PreferredHostEntry[]>([]);
export const cdnState = signal<CdnOptimizeState>({
  eligible_nodes: [],
  has_backup: false,
  applied_host: null,
  expanded_count: 0,
});
export const probingCdn = signal<boolean>(false);

export const yamlDraft = signal<string>("");
export const yamlEditorOpen = signal<boolean>(false);
export const connSearch = signal<string>("");
export const logFilter = signal<"all" | "info" | "warn" | "error">("all");
export const ruleFilter = signal<string>("all");

export const toastText = signal<string | null>(null);
export const copiedEnv = signal<boolean>(false);
export const launchAtLogin = signal<boolean>(false);
export const currentLang = signal<"zh-CN" | "en">("zh-CN");
export const appearancePref = signal<"system" | "light" | "dark">("system");

// Dual-Layer Updater Signals (Layer 1: OTA .nshpkg / .nshpatch, Layer 2: App binary zstd diff)
export const updateChannel = signal<"stable" | "beta" | "canary">("stable");
export const packageUpdate = signal<PackageUpdate | null>(null);
export const packageReady = signal<boolean>(false);
export const appUpdate = signal<AppUpdate | null>(null);
export const appUpdateReady = signal<boolean>(false);
export const updateDismissed = signal<boolean>(false);
export const updateBusy = signal<boolean>(false);
export const updateProgress = signal<number>(0);
export const updateStatusMsg = signal<string>("");

export const readyUpdateVersion = computed(() => {
  if (packageReady()) return packageUpdate()?.version ?? "";
  if (appUpdateReady()) return appUpdate()?.version ?? "";
  return null;
});

export const activeProfile = computed(() => {
  const s = snapshot();
  return s.profiles.find((p) => p.id === s.active_profile_id) ?? s.profiles[0] ?? null;
});

let toastTimer: ReturnType<typeof setTimeout> | null = null;
export function notify(msg: string) {
  toastText.set(msg);
  if (toastTimer) clearTimeout(toastTimer);
  toastTimer = setTimeout(() => {
    toastText.set(null);
  }, 2400);
}

export function formatBytes(bytes: number): string {
  if (!bytes || bytes < 1024) return `${Math.round(bytes || 0)} B`;
  const kb = bytes / 1024;
  if (kb < 1024) return `${kb.toFixed(1)} KB`;
  const mb = kb / 1024;
  if (mb < 1024) return `${mb.toFixed(2)} MB`;
  return `${(mb / 1024).toFixed(2)} GB`;
}

export function formatSpeed(bps: number): string {
  if (!bps || bps <= 0) return "0 B/s";
  if (bps < 1024) return `${Math.round(bps)} B/s`;
  const kb = bps / 1024;
  if (kb < 1024) return `${Math.round(kb)} KB/s`;
  return `${(kb / 1024).toFixed(1)} MB/s`;
}

export function formatUptime(secs: number): string {
  const h = Math.floor(secs / 3600);
  const m = Math.floor((secs % 3600) / 60);
  const s = secs % 60;
  if (h > 0) return `${h}h ${m}m`;
  if (m > 0) return `${m}m ${s}s`;
  return `${s}s`;
}

let pollingHandle: ReturnType<typeof setInterval> | null = null;
let updateCheckHandle: ReturnType<typeof setInterval> | null = null;
let initialized = false;

export async function refreshSnapshot() {
  try {
    const raw = await HiclashCore.getSnapshot();
    const parsed = JSON.parse(raw) as CoreSnapshot;
    snapshot.set(parsed);
    if (!selectedGroup() && parsed.groups.length > 0) {
      selectedGroup.set(parsed.groups[0].name);
    }
    if (!popoverGroup() && parsed.groups.length > 0) {
      popoverGroup.set(parsed.groups[0].name);
    }
  } catch (err) {
    console.warn("refreshSnapshot failed", err);
  }
}

export async function refreshAuxData() {
  try {
    const [nodesRaw, hostsRaw, cdnRaw, cfg] = await Promise.all([
      HiclashCore.getCustomNodes(),
      HiclashCore.getPreferredHosts(),
      HiclashCore.getCdnState(),
      HiclashCore.getConfigYaml(),
    ]);
    customNodes.set(JSON.parse(nodesRaw));
    preferredHosts.set(JSON.parse(hostsRaw));
    cdnState.set(JSON.parse(cdnRaw));
    yamlDraft.set(cfg);
  } catch (err) {
    console.warn("refreshAuxData failed", err);
  }
}

export function initStore() {
  if (initialized) return;
  initialized = true;

  Application.launchAtLogin().then(launchAtLogin.set).catch(() => {});
  void refreshSnapshot();
  void refreshAuxData();

  HiclashCore.startCore()
    .then(() => refreshSnapshot())
    .catch((err: unknown) => {
      const msg = err instanceof Error ? err.message : String(err);
      if (msg) notify(msg);
      void refreshSnapshot();
    });

  pollingHandle = setInterval(() => {
    void refreshSnapshot();
  }, 1500);

  setTimeout(() => {
    void checkAllUpdates(true);
  }, 8000);

  updateCheckHandle = setInterval(() => {
    void checkAllUpdates(true);
  }, 4 * 60 * 60 * 1000);
}

export function disposeStore() {
  if (pollingHandle) {
    clearInterval(pollingHandle);
    pollingHandle = null;
  }
  if (updateCheckHandle) {
    clearInterval(updateCheckHandle);
    updateCheckHandle = null;
  }
}

export async function toggleCoreRunning() {
  if (snapshot().running) {
    await HiclashCore.stopCore();
    notify(t("toast.core_stopped"));
  } else {
    try {
      const addr = await HiclashCore.startCore();
      notify(t("toast.core_started", { addr }));
    } catch (e) {
      notify(e instanceof Error ? e.message : String(e));
    }
  }
  await refreshSnapshot();
}

export async function setRoutingMode(mode: string) {
  await HiclashCore.setMode(mode);
  await refreshSnapshot();
}

export async function toggleSystemProxy() {
  const next = !snapshot().system_proxy;
  try {
    const msg = await HiclashCore.setSystemProxy(next);
    notify(msg);
  } catch (e) {
    notify(e instanceof Error ? e.message : String(e));
  }
  await refreshSnapshot();
}

export async function toggleTunMode() {
  const next = !snapshot().tun_enabled;
  try {
    await HiclashCore.setTunMode(next);
    notify(next ? t("toast.tun_enabled") : t("toast.tun_disabled"));
  } catch (e) {
    notify(e instanceof Error ? e.message : String(e));
  }
  await refreshSnapshot();
}

export async function toggleAllowLan() {
  const next = !snapshot().allow_lan;
  await HiclashCore.setAllowLan(next);
  await refreshSnapshot();
}

export async function toggleLaunchAtLogin() {
  try {
    const next = !launchAtLogin();
    await Application.setLaunchAtLogin(next);
    launchAtLogin.set(await Application.launchAtLogin());
  } catch (e) {
    notify(e instanceof Error ? e.message : String(e));
  }
}

let copiedEnvTimer: ReturnType<typeof setTimeout> | null = null;
export async function copyProxyEnvCmd() {
  const addr = snapshot().listen_addr;
  const cmd = `export https_proxy=http://${addr} http_proxy=http://${addr} all_proxy=socks5://${addr}`;
  try {
    await Clipboard.writeText(cmd);
    copiedEnv.set(true);
    if (copiedEnvTimer) clearTimeout(copiedEnvTimer);
    copiedEnvTimer = setTimeout(() => copiedEnv.set(false), 1500);
    notify(t("toast.copied_env", { addr }));
  } catch (e) {
    notify(e instanceof Error ? e.message : String(e));
  }
}

export async function switchProxyNode(group: string, proxy: string) {
  try {
    await HiclashCore.selectProxy(group, proxy);
    notify(`${group} -> ${proxy}`);
    await refreshSnapshot();
  } catch (e) {
    notify(e instanceof Error ? e.message : String(e));
  }
}

export async function testGroupNodes(groupName: string) {
  if (testingGroup()) return;
  const grp = snapshot().groups.find((g) => g.name === groupName);
  if (!grp) return;
  testingGroup.set(true);
  try {
    await Promise.allSettled(
      grp.all.slice(0, 24).map((name) =>
        HiclashCore.testNodeDelay(name).then((ms) => {
          const cur = snapshot();
          snapshot.set({
            ...cur,
            proxies: cur.proxies.map((p) =>
              p.name === name ? { ...p, delay_ms: ms } : p,
            ),
          });
        }),
      ),
    );
    await refreshSnapshot();
    notify(t("toast.latency_done"));
  } finally {
    testingGroup.set(false);
  }
}

export async function importProfileInput(name: string, raw: string) {
  try {
    await HiclashCore.importProfile(name, raw);
    await Promise.all([refreshSnapshot(), refreshAuxData()]);
    notify(t("toast.profile_imported"));
  } catch (e) {
    notify(e instanceof Error ? e.message : String(e));
  }
}

export async function activateProfile(id: string) {
  try {
    await HiclashCore.selectProfile(id);
    await Promise.all([refreshSnapshot(), refreshAuxData()]);
    notify(t("toast.profile_switched"));
  } catch (e) {
    notify(e instanceof Error ? e.message : String(e));
  }
}

export async function refreshProfile(id: string) {
  try {
    await HiclashCore.updateProfile(id);
    await Promise.all([refreshSnapshot(), refreshAuxData()]);
    notify(t("toast.profile_updated"));
  } catch (e) {
    notify(e instanceof Error ? e.message : String(e));
  }
}

export async function refreshAllProfiles() {
  try {
    const count = await HiclashCore.updateAllProfiles();
    await Promise.all([refreshSnapshot(), refreshAuxData()]);
    notify(t("toast.profiles_updated", { count: String(count) }));
  } catch (e) {
    notify(e instanceof Error ? e.message : String(e));
  }
}

export async function saveConfigYaml(yaml: string) {
  try {
    await HiclashCore.applyConfigYaml(yaml);
    yamlEditorOpen.set(false);
    await Promise.all([refreshSnapshot(), refreshAuxData()]);
    notify(t("toast.config_saved"));
  } catch (e) {
    notify(e instanceof Error ? e.message : String(e));
  }
}

export async function probeCdnPool(sni?: string | null) {
  if (probingCdn()) return;
  probingCdn.set(true);
  try {
    const raw = await HiclashCore.probePreferredHosts(sni ?? null);
    preferredHosts.set(JSON.parse(raw));
    notify(t("toast.probe_done"));
  } finally {
    probingCdn.set(false);
  }
}

export async function applyCdnHost(host: string) {
  try {
    const count = await HiclashCore.applyCdnHost(host, null);
    await Promise.all([refreshSnapshot(), refreshAuxData()]);
    notify(t("toast.cdn_applied", { host, count: String(count) }));
  } catch (e) {
    notify(e instanceof Error ? e.message : String(e));
  }
}

export async function expandCdnAuto() {
  try {
    const top = preferredHosts()
      .filter((h) => !h.failed)
      .slice(0, 6)
      .map((h) => h.host);
    const count = await HiclashCore.expandCdnNodes(JSON.stringify(top), null);
    await Promise.all([refreshSnapshot(), refreshAuxData()]);
    notify(t("toast.cdn_expanded", { count: String(count) }));
  } catch (e) {
    notify(e instanceof Error ? e.message : String(e));
  }
}

export async function restoreCdnBackup() {
  try {
    await HiclashCore.restoreCdnOriginal();
    await Promise.all([refreshSnapshot(), refreshAuxData()]);
    notify(t("toast.cdn_restored"));
  } catch (e) {
    notify(e instanceof Error ? e.message : String(e));
  }
}

export function switchLanguage(lang: "zh-CN" | "en") {
  currentLang.set(lang);
  setLocale(lang);
}

export function switchAppearance(pref: "system" | "light" | "dark") {
  appearancePref.set(pref);
  setColorScheme(pref);
}

export async function checkAllUpdates(quiet = false) {
  if (updateBusy()) return;
  updateBusy.set(true);
  updateStatusMsg.set(quiet ? "" : t("toast.checking_updates"));
  let shouldSilentDownload = false;
  try {
    const channel = updateChannel();
    const pkg = await checkForPackage({ locale: currentLang() });
    if (pkg) {
      const isNew = packageUpdate()?.build !== pkg.build;
      packageUpdate.set(pkg);
      if (isNew) {
        packageReady.set(false);
        updateDismissed.set(false);
      }
      updateStatusMsg.set(t("toast.ota_found", { version: pkg.version, build: String(pkg.build) }));
      shouldSilentDownload = quiet && !packageReady();
      return;
    }
    const upd = await checkForUpdate({
      channel: channel === "stable" ? undefined : channel,
      locale: currentLang(),
    });
    const isNewApp = upd && appUpdate()?.version !== upd.version;
    appUpdate.set(upd);
    if (!upd && !quiet) {
      updateStatusMsg.set(t("toast.up_to_date"));
    } else if (upd) {
      if (isNewApp) {
        appUpdateReady.set(false);
        updateDismissed.set(false);
      }
      updateStatusMsg.set(t("toast.app_found", { version: upd.version }));
      shouldSilentDownload = quiet && upd.canInstall && !appUpdateReady();
    }
  } catch (e) {
    if (!quiet) {
      updateStatusMsg.set(e instanceof Error ? e.message : String(e));
    }
  } finally {
    updateBusy.set(false);
  }
  if (shouldSilentDownload) {
    void downloadAndPrepareUpdate();
  }
}

export async function downloadAndPrepareUpdate() {
  if (updateBusy()) return;
  updateBusy.set(true);
  updateProgress.set(0);
  try {
    if (packageUpdate()) {
      await downloadPackage(({ received, total }) => {
        updateProgress.set(total ? Math.min(1, received / total) : 0);
      });
      packageReady.set(true);
      updateStatusMsg.set(t("toast.ota_ready_msg"));
      return;
    }
    const upd = appUpdate();
    if (!upd) return;
    if (!upd.canInstall) {
      await openUrl(upd.url);
      return;
    }
    await downloadUpdate(({ received, total }) => {
      updateProgress.set(total ? Math.min(1, received / total) : 0);
    });
    appUpdateReady.set(true);
    updateStatusMsg.set(t("toast.app_ready_msg"));
  } catch (e) {
    updateStatusMsg.set(e instanceof Error ? e.message : String(e));
  } finally {
    updateBusy.set(false);
  }
}

export async function applyReadyUpdate(onQuit = false) {
  try {
    if (packageReady()) {
      await restartToPackage();
      return;
    }
    if (appUpdateReady()) {
      if (onQuit) {
        await installOnQuit();
        notify(t("toast.install_on_quit"));
      } else {
        await installAndRestart();
      }
    }
  } catch (e) {
    notify(e instanceof Error ? e.message : String(e));
  }
}

export function getVersionSummary(): string {
  const sh = shellInfo();
  const pkg = runningPackage();
  const base = sh.version ? `v${sh.version} (#${sh.build ?? 1})` : t("settings.dev_build");
  return pkg ? `${base} · OTA v${pkg.version} (#${pkg.build})` : `${base} · NSH ${sh.nshVersion}`;
}
