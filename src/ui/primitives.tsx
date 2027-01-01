import { Text, View, type JSX, type TextStyle, type ViewProps, type ViewStyle } from "nsh";
import { Button, Switch } from "nsh/base";
import { Icon, type IconName } from "./icons";

export const TABULAR_NUMS: TextStyle = { fontVariant: ["tabular-nums"] };
export const SQUIRCLE: ViewStyle = { borderCurve: "continuous" };
export const INTERACTIVE_TRANSITION: ViewStyle = {
  transitionProperty: "colors, opacity, transform",
  transitionDuration: "160ms",
  transitionTimingFunction: "cubic-bezier(0.22, 1, 0.36, 1)",
};

export const INPUT_CLS =
  "text-zinc-900 dark:text-zinc-100 placeholder:text-zinc-400 dark:placeholder:text-zinc-500 caret-[#6C4DFF] dark:caret-[#A491FF]";

export function Card(props: { class?: string; children?: JSX.Element } & Partial<ViewProps>) {
  return (
    <View
      class={`rounded-2xl border border-zinc-900/7 bg-[#F6F7FB] p-4 dark:border-white/8 dark:bg-[#191C26] ${props.class ?? ""}`}
      style={[SQUIRCLE, props.style]}
    >
      {props.children}
    </View>
  );
}

export function Btn(props: {
  label: string;
  icon?: IconName;
  variant?: "default" | "primary" | "danger" | "ghost";
  size?: "sm" | "md";
  disabled?: boolean;
  onPress: () => void;
  class?: string;
}) {
  const variant = () => props.variant ?? "default";
  const sizeCls = () =>
    props.size === "sm" ? "h-[26px] px-2.5 text-[11.5px] rounded-lg" : "h-8 px-3.5 text-[12.5px] rounded-[10px]";
  const colorCls = () =>
    variant() === "primary"
      ? "bg-[#6C4DFF] hover:bg-[#5E3FF2] dark:bg-[#8E75FF] dark:hover:bg-[#9E88FF]"
      : variant() === "danger"
      ? "bg-rose-500/12 border border-rose-500/25 hover:bg-rose-500/18"
      : variant() === "ghost"
      ? "bg-transparent hover:bg-zinc-900/5 dark:hover:bg-white/8"
      : "bg-white hover:bg-zinc-50 dark:bg-[#232735] dark:hover:bg-[#2B3042] border border-zinc-900/9 dark:border-white/10";
  const textCls = () =>
    variant() === "primary"
      ? "text-white font-semibold"
      : variant() === "danger"
      ? "text-rose-600 dark:text-rose-400 font-semibold"
      : variant() === "ghost"
      ? "text-zinc-600 dark:text-zinc-300 font-medium"
      : "text-zinc-800 dark:text-zinc-100 font-medium";

  return (
    <Button
      disabled={props.disabled}
      onPress={props.onPress}
      class={`flex-row items-center justify-center gap-1.5 active:scale-[0.98] disabled:opacity-45 ${sizeCls()} ${colorCls()} ${props.class ?? ""}`}
      style={[SQUIRCLE, INTERACTIVE_TRANSITION]}
    >
      <If when={Boolean(props.icon)}>
        <Icon
          name={props.icon!}
          size={props.size === "sm" ? 12.5 : 13.5}
          color={variant() === "primary" ? "#FFFFFF" : variant() === "danger" ? "#F43F5E" : undefined}
          tone={variant() === "ghost" ? "secondary" : "primary"}
        />
      </If>
      <Text class={textCls()}>{props.label}</Text>
    </Button>
  );
}

export function IconBtn(props: {
  icon: IconName;
  size?: number;
  active?: boolean;
  tone?: "primary" | "secondary" | "muted" | "accent" | "green" | "danger";
  accessibilityLabel?: string;
  onPress: () => void;
  class?: string;
}) {
  return (
    <Button
      accessibilityLabel={props.accessibilityLabel}
      onPress={props.onPress}
      class={`h-7 w-7 items-center justify-center rounded-lg active:scale-[0.95] ${
        props.active
          ? "bg-emerald-500/15"
          : "bg-transparent hover:bg-zinc-900/6 dark:hover:bg-white/10"
      } ${props.class ?? ""}`}
      style={[SQUIRCLE, INTERACTIVE_TRANSITION]}
    >
      <Icon
        name={props.icon}
        size={props.size ?? 14}
        tone={props.active ? "green" : (props.tone ?? "secondary")}
      />
    </Button>
  );
}

export function Pill(props: {
  label: string;
  tone?: "neutral" | "accent" | "green" | "amber" | "rose";
  tabular?: boolean;
  class?: string;
}) {
  const tone = () => props.tone ?? "neutral";
  const bg = () =>
    tone() === "accent"
      ? "bg-[#6C4DFF]/12 dark:bg-[#8E75FF]/18"
      : tone() === "green"
      ? "bg-emerald-500/12"
      : tone() === "amber"
      ? "bg-amber-500/12"
      : tone() === "rose"
      ? "bg-rose-500/12"
      : "bg-zinc-900/6 dark:bg-white/9";
  const fg = () =>
    tone() === "accent"
      ? "text-[#6C4DFF] dark:text-[#A491FF]"
      : tone() === "green"
      ? "text-emerald-600 dark:text-emerald-400"
      : tone() === "amber"
      ? "text-amber-600 dark:text-amber-400"
      : tone() === "rose"
      ? "text-rose-600 dark:text-rose-400"
      : "text-zinc-600 dark:text-zinc-300";

  return (
    <View class={`items-center justify-center rounded-md px-2 py-0.5 ${bg()} ${props.class ?? ""}`} style={SQUIRCLE}>
      <Text class={`text-[11.5px] font-semibold ${fg()}`} style={props.tabular ? TABULAR_NUMS : undefined}>
        {props.label}
      </Text>
    </View>
  );
}

export function DelayPill(props: { ms: number | null }) {
  const label = () => {
    const ms = props.ms;
    return ms === null || ms <= 0 ? "—" : `${ms} ms`;
  };
  const cls = () => {
    const ms = props.ms;
    if (ms === null || ms <= 0) return "text-[11.5px] font-medium text-zinc-400 dark:text-zinc-400";
    if (ms < 80) return "text-[11.5px] font-semibold text-emerald-600 dark:text-emerald-400";
    if (ms < 160) return "text-[11.5px] font-semibold text-amber-600 dark:text-amber-400";
    return "text-[11.5px] font-semibold text-rose-600 dark:text-rose-400";
  };

  return (
    <Text class={cls()} style={TABULAR_NUMS}>
      {label()}
    </Text>
  );
}

export function SwitchRow(props: {
  title: string;
  subtitle?: string;
  checked: boolean;
  green?: boolean;
  compact?: boolean;
  divider?: boolean;
  onChange: () => void;
}) {
  const baseCls = props.compact
    ? "flex-row items-center justify-between gap-2.5 py-1.5"
    : "flex-row items-center justify-between gap-3 py-2.5";
  const divCls = props.divider ? "border-t border-zinc-900/6 dark:border-white/7" : "";

  return (
    <View class={`${baseCls} ${divCls}`}>
      <View class="flex-1 gap-0.5">
        <Text
          class={`${props.compact ? "text-[12.5px] font-medium" : "text-[12.5px] font-semibold"} text-zinc-900 dark:text-zinc-100`}
        >
          {props.title}
        </Text>
        <If when={Boolean(props.subtitle)}>
          <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400" style={TABULAR_NUMS}>
            {props.subtitle ?? ""}
          </Text>
        </If>
      </View>
      <Switch
        accessibilityLabel={props.title}
        checked={props.checked}
        onChange={props.onChange}
        trackClass={`h-[18px] w-[32px] rounded-full p-[2px] bg-zinc-300/90 dark:bg-white/18 ${
          props.green ? "checked:bg-emerald-500" : "checked:bg-[#6C4DFF] dark:checked:bg-[#8E75FF]"
        }`}
        thumbClass="h-[14px] w-[14px] rounded-full bg-white checked:translate-x-[14px]"
      />
    </View>
  );
}

export function Segmented(props: {
  items: { id: string; label: string }[];
  value: string;
  onSelect: (id: string) => void;
}) {
  return (
    <View
      class="flex-row rounded-[9px] border border-zinc-900/7 bg-zinc-900/5 p-[2px] dark:border-white/8 dark:bg-white/7"
      style={SQUIRCLE}
    >
      <Each of={props.items} key={(it) => it.id}>
        {(item) => {
          const active = () => props.value === item().id;
          return (
            <Button
              onPress={() => props.onSelect(item().id)}
              class={`flex-1 items-center justify-center rounded-[7px] px-2.5 py-1 ${
                active() ? "bg-white dark:bg-[#2A2F3E]" : "bg-transparent hover:bg-zinc-900/4 dark:hover:bg-white/4"
              }`}
              style={[SQUIRCLE, INTERACTIVE_TRANSITION]}
            >
              <Text
                class={`text-[11.5px] ${
                  active()
                    ? "font-semibold text-zinc-900 dark:text-zinc-100"
                    : "font-medium text-zinc-500 dark:text-zinc-400"
                }`}
              >
                {item().label}
              </Text>
            </Button>
          );
        }}
      </Each>
    </View>
  );
}

export function ProgressBar(props: { percent: number; class?: string }) {
  const widthPct = (): `${number}%` => `${Math.max(0, Math.min(100, props.percent))}%`;
  return (
    <View class={`h-1.5 w-full overflow-hidden rounded-full bg-zinc-900/8 dark:bg-white/10 ${props.class ?? ""}`}>
      <View
        class="h-full rounded-full bg-[#6C4DFF] dark:bg-[#8E75FF]"
        style={{ width: widthPct() }}
      />
    </View>
  );
}

export function PageHeader(props: { title: string; subtitle?: string; right?: JSX.Element }) {
  return (
    <View class="mb-4 flex-row items-end justify-between gap-4">
      <View class="flex-1 gap-1">
        <Text
          class="text-[20px] font-bold text-zinc-900 dark:text-zinc-100"
          style={{ letterSpacing: -0.45 }}
        >
          {props.title}
        </Text>
        <If when={Boolean(props.subtitle)}>
          <Text class="text-[12.5px] text-zinc-500 dark:text-zinc-400">{props.subtitle ?? ""}</Text>
        </If>
      </View>
      <If when={Boolean(props.right)}>
        <View class="flex-row items-center gap-2">{props.right}</View>
      </If>
    </View>
  );
}
