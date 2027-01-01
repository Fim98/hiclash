import { colorScheme, Image } from "nsh";
import boltSvg from "../../assets/icons/bolt.svg";
import cdnSvg from "../../assets/icons/cdn.svg";
import checkSvg from "../../assets/icons/check.svg";
import chevronLeftSvg from "../../assets/icons/chevron-left.svg";
import chevronRightSvg from "../../assets/icons/chevron-right.svg";
import connectionsSvg from "../../assets/icons/connections.svg";
import copySvg from "../../assets/icons/copy.svg";
import logsSvg from "../../assets/icons/logs.svg";
import overviewSvg from "../../assets/icons/overview.svg";
import powerSvg from "../../assets/icons/power.svg";
import profilesSvg from "../../assets/icons/profiles.svg";
import proxiesSvg from "../../assets/icons/proxies.svg";
import refreshSvg from "../../assets/icons/refresh.svg";
import rulesSvg from "../../assets/icons/rules.svg";
import settingsSvg from "../../assets/icons/settings.svg";
import windowSvg from "../../assets/icons/window.svg";

const ICON_MAP = {
  copy: copySvg,
  check: checkSvg,
  window: windowSvg,
  "chevron-right": chevronRightSvg,
  "chevron-left": chevronLeftSvg,
  overview: overviewSvg,
  proxies: proxiesSvg,
  profiles: profilesSvg,
  cdn: cdnSvg,
  connections: connectionsSvg,
  logs: logsSvg,
  rules: rulesSvg,
  settings: settingsSvg,
  bolt: boltSvg,
  refresh: refreshSvg,
  power: powerSvg,
} as const;

export type IconName = keyof typeof ICON_MAP;

export function Icon(props: {
  name: IconName;
  size?: number;
  tone?: "primary" | "secondary" | "muted" | "accent" | "green" | "danger";
  color?: string;
}) {
  const size = props.size ?? 14;
  const resolvedColor = () => {
    if (props.color) return props.color;
    const dark = colorScheme() === "dark";
    switch (props.tone ?? "secondary") {
      case "primary":
        return dark ? "#F3F4F8" : "#11131A";
      case "muted":
        return dark ? "#72788D" : "#8E94A4";
      case "accent":
        return dark ? "#A491FF" : "#6C4DFF";
      case "green":
        return "#10B981";
      case "danger":
        return "#F43F5E";
      default:
        return dark ? "#A1A7B8" : "#5A6072";
    }
  };

  return (
    <Image
      src={ICON_MAP[props.name]}
      style={{
        width: size,
        height: size,
        tintColor: resolvedColor(),
      }}
    />
  );
}
