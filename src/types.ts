export type PageId =
  | "overview"
  | "proxies"
  | "profiles"
  | "cdn"
  | "connections"
  | "logs"
  | "rules"
  | "settings";

export type PopoverRoute = "home" | "group" | "profiles" | "cdn" | "core";

export interface ProxyNodeView {
  name: string;
  kind: string;
  endpoint: string;
  supported: boolean;
  delay_ms: number | null;
  delay_error: string | null;
}

export interface ProxyGroupView {
  name: string;
  group_type: string;
  now: string;
  all: string[];
  url: string;
}

export interface RuleInfo {
  index: number;
  rule_type: string;
  payload: string;
  target: string;
  raw: string;
}

export interface ConnectionRecord {
  id: string;
  inbound: string;
  target: string;
  rule: string;
  chain: string[];
  upload: number;
  download: number;
  active: boolean;
  started_at: string;
}

export interface LogEntry {
  id: number;
  time: string;
  level: string;
  message: string;
}

export interface ProfileMeta {
  id: string;
  name: string;
  url: string | null;
  updated_at: string;
  node_count: number;
  rule_count: number;
  upload_used: number | null;
  download_used: number | null;
  total_quota: number | null;
  expire_ts: number | null;
}

export interface ParsedProxyNode {
  id: string;
  name: string;
  kind: string;
  server: string;
  port: number;
  raw_link: string;
}

export interface PreferredHostEntry {
  host: string;
  port: number | null;
  latency_ms: number | null;
  failed: boolean;
}

export interface CdnNodeSummary {
  name: string;
  type: string;
  server: string;
  network: string;
  sni: string | null;
}

export interface CdnOptimizeState {
  eligible_nodes: CdnNodeSummary[];
  has_backup: boolean;
  applied_host: string | null;
  expanded_count: number;
}

export interface CoreSnapshot {
  running: boolean;
  system_proxy: boolean;
  tun_enabled: boolean;
  tun_device: string | null;
  allow_lan: boolean;
  listen_addr: string;
  config_path: string;
  mode: string;
  uptime_secs: number;
  upload_total: number;
  download_total: number;
  upload_speed: number;
  download_speed: number;
  active_connections: number;
  active_profile_id: string;
  profiles: ProfileMeta[];
  groups: ProxyGroupView[];
  proxies: ProxyNodeView[];
  rules: RuleInfo[];
  connections: ConnectionRecord[];
  logs: LogEntry[];
  core_version: string;
  last_error: string | null;
}

export const EMPTY_SNAPSHOT: CoreSnapshot = {
  running: false,
  system_proxy: false,
  tun_enabled: false,
  tun_device: null,
  allow_lan: false,
  listen_addr: "127.0.0.1:7890",
  config_path: "~/.config/hiclash/config.yaml",
  mode: "rule",
  uptime_secs: 0,
  upload_total: 0,
  download_total: 0,
  upload_speed: 0,
  download_speed: 0,
  active_connections: 0,
  active_profile_id: "default",
  profiles: [],
  groups: [],
  proxies: [],
  rules: [],
  connections: [],
  logs: [],
  core_version: "Mihomo",
  last_error: null,
};
