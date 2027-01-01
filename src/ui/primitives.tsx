import { Text, View, type JSX, type ViewProps } from "nsh";
import { Button, Switch } from "nsh/base";
import { Icon, type IconName } from "./icons";

export function Card(props: { class?: string; children?: JSX.Element } & Partial<ViewProps>) {
  return (
    <View
      class={`rounded-2xl border border-zinc-900/10 bg-zinc-100/80 p-4 dark:border-white/10 dark:bg-[#1B1E28] ${props.class ?? ""}`}
      style={props.style}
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
  const variant = props.variant ?? "default";
  const sizeCls = props.size === "sm" ? "h-[26px] px-2.5 text-[11.5px] rounded-md" : "h-8 px-3 text-xs rounded-lg";
  const colorCls =
    variant === "primary"
      ? "bg-[#6C4DFF] dark:bg-[#8E75FF]"
      : variant === "danger"
      ? "bg-rose-500/15 border border-rose-500/30"
      : variant === "ghost"
      ? "bg-transparent hover:bg-zinc-900/6 dark:hover:bg-white/10"
      : "bg-white dark:bg-[#232734] border border-zinc-900/10 dark:border-white/10";
  const textCls =
    variant === "primary"
      ? "text-white font-semibold"
      : variant === "danger"
      ? "text-rose-500 font-semibold"
      : "text-zinc-800 dark:text-zinc-100 font-medium";

  return (
    <Button
      disabled={props.disabled}
      onPress={props.onPress}
      class={`flex-row items-center justify-center gap-1.5 active:scale-[0.97] disabled:opacity-50 ${sizeCls} ${colorCls} ${props.class ?? ""}`}
    >
      <If when={Boolean(props.icon)}>
        <Icon
          name={props.icon!}
          size={props.size === "sm" ? 12.5 : 13.5}
          color={variant === "primary" ? "#FFFFFF" : variant === "danger" ? "#F43F5E" : undefined}
          tone={variant === "ghost" ? "secondary" : "primary"}
        />
      </If>
      <Text class={textCls}>{props.label}</Text>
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
      class={`h-[26px] w-[26px] items-center justify-center rounded-md active:scale-[0.94] ${
        props.active
          ? "bg-emerald-500/15"
          : "bg-transparent hover:bg-zinc-900/7 dark:hover:bg-white/10"
      } ${props.class ?? ""}`}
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
  class?: string;
}) {
  const tone = props.tone ?? "neutral";
  const bg =
    tone === "accent"
      ? "bg-[#6C4DFF]/15 dark:bg-[#8E75FF]/20"
      : tone === "green"
      ? "bg-emerald-500/15"
      : tone === "amber"
      ? "bg-amber-500/15"
      : tone === "rose"
      ? "bg-rose-500/15"
      : "bg-zinc-900/8 dark:bg-white/10";
  const fg =
    tone === "accent"
      ? "text-[#6C4DFF] dark:text-[#A491FF]"
      : tone === "green"
      ? "text-emerald-600 dark:text-emerald-400"
      : tone === "amber"
      ? "text-amber-600 dark:text-amber-400"
      : tone === "rose"
      ? "text-rose-600 dark:text-rose-400"
      : "text-zinc-600 dark:text-zinc-300";

  return (
    <View class={`rounded-full px-2 py-0.5 items-center justify-center ${bg} ${props.class ?? ""}`}>
      <Text class={`text-[11px] font-semibold ${fg}`}>{props.label}</Text>
    </View>
  );
}

export function DelayPill(props: { ms: number | null }) {
  const ms = props.ms;
  if (ms === null || ms <= 0) {
    return <Pill label="—" tone="neutral" />;
  }
  const tone = ms < 80 ? "green" : ms < 160 ? "amber" : "rose";
  return <Pill label={`${ms}ms`} tone={tone} />;
}

export function SwitchRow(props: {
  title: string;
  subtitle?: string;
  checked: boolean;
  green?: boolean;
  compact?: boolean;
  onChange: () => void;
}) {
  const containerCls = props.compact
    ? "flex-row items-center justify-between gap-2.5 px-0.5 py-1"
    : "flex-row items-center justify-between gap-3 rounded-xl border border-zinc-900/8 bg-white px-3 py-2.5 dark:border-white/8 dark:bg-[#14161D]";

  return (
    <View class={containerCls}>
      <View class="flex-1 gap-0.5">
        <Text
          class={`${props.compact ? "text-[12.5px] font-medium" : "text-[12.5px] font-semibold"} text-zinc-900 dark:text-zinc-100`}
        >
          {props.title}
        </Text>
        <If when={Boolean(props.subtitle)}>
          <Text class="text-[11px] text-zinc-500 dark:text-zinc-400">{props.subtitle ?? ""}</Text>
        </If>
      </View>
      <Switch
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
    <View class="flex-row rounded-lg border border-zinc-900/8 bg-zinc-900/6 p-[2px] dark:border-white/10 dark:bg-white/8">
      <Each of={props.items} key={(it) => it.id}>
        {(item) => {
          const active = () => props.value === item().id;
          return (
            <Button
              onPress={() => props.onSelect(item().id)}
              class={`flex-1 items-center justify-center rounded-[6px] px-2 py-1 ${
                active() ? "bg-white dark:bg-[#2A2F3D]" : "bg-transparent"
              }`}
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
  const pct = Math.max(0, Math.min(100, props.percent));
  return (
    <View class={`h-1.5 w-full overflow-hidden rounded-full bg-zinc-300/60 dark:bg-white/10 ${props.class ?? ""}`}>
      <View
        class="h-full rounded-full bg-[#6C4DFF] dark:bg-[#8E75FF]"
        style={{ width: `${pct}%` }}
      />
    </View>
  );
}

export function PageHeader(props: { title: string; subtitle?: string; right?: JSX.Element }) {
  return (
    <View class="mb-4 flex-row items-start justify-between gap-3">
      <View class="flex-1 gap-0.5">
        <Text class="text-lg font-bold text-zinc-900 dark:text-zinc-100">{props.title}</Text>
        <If when={Boolean(props.subtitle)}>
          <Text class="text-xs text-zinc-500 dark:text-zinc-400">{props.subtitle ?? ""}</Text>
        </If>
      </View>
      <If when={Boolean(props.right)}>
        <View class="flex-row items-center gap-2">{props.right}</View>
      </If>
    </View>
  );
}
