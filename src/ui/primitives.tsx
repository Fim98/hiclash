import { Text, View, type JSX, type ViewProps } from "nsh";
import { Button, Switch } from "nsh/base";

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
  variant?: "default" | "primary" | "danger";
  size?: "sm" | "md";
  disabled?: boolean;
  onPress: () => void;
  class?: string;
}) {
  const variant = props.variant ?? "default";
  const sizeCls = props.size === "sm" ? "h-7 px-2.5 text-xs rounded-lg" : "h-8 px-3 text-xs rounded-lg";
  const colorCls =
    variant === "primary"
      ? "bg-[#6C4DFF] dark:bg-[#8E75FF]"
      : variant === "danger"
      ? "bg-rose-500/15 border border-rose-500/30"
      : "bg-white dark:bg-[#232734] border border-zinc-900/12 dark:border-white/12";
  const textCls =
    variant === "primary"
      ? "text-white font-semibold"
      : variant === "danger"
      ? "text-rose-500 font-semibold"
      : "text-zinc-900 dark:text-zinc-100 font-medium";

  return (
    <Button
      disabled={props.disabled}
      onPress={props.onPress}
      class={`items-center justify-center active:scale-[0.97] disabled:opacity-50 ${sizeCls} ${colorCls} ${props.class ?? ""}`}
    >
      <Text class={textCls}>{props.label}</Text>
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
  onChange: () => void;
}) {
  return (
    <View class="flex-row items-center justify-between gap-3 rounded-xl border border-zinc-900/8 bg-white px-3 py-2.5 dark:border-white/8 dark:bg-[#14161D]">
      <View class="flex-1 gap-0.5">
        <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">{props.title}</Text>
        <If when={Boolean(props.subtitle)}>
          <Text class="text-[11px] text-zinc-500 dark:text-zinc-400">{props.subtitle ?? ""}</Text>
        </If>
      </View>
      <Switch
        checked={props.checked}
        onChange={props.onChange}
        trackClass={`h-5 w-9 rounded-full p-0.5 bg-zinc-300 dark:bg-zinc-700 ${
          props.green ? "checked:bg-emerald-500" : "checked:bg-[#6C4DFF] dark:checked:bg-[#8E75FF]"
        }`}
        thumbClass="h-4 w-4 rounded-full bg-white checked:translate-x-4"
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
    <View class="flex-row rounded-xl border border-zinc-900/10 bg-zinc-200/70 p-0.5 dark:border-white/10 dark:bg-[#101218]">
      <Each of={props.items} key={(it) => it.id}>
        {(item) => {
          const active = () => props.value === item().id;
          return (
            <Button
              onPress={() => props.onSelect(item().id)}
              class={`flex-1 items-center justify-center rounded-lg px-2.5 py-1 ${
                active() ? "bg-white dark:bg-[#232734]" : "bg-transparent"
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
