import { Scroll, Text, View } from "nsh";
import { t } from "nsh/i18n";
import { HiclashCore } from "hiclash-native";
import { logFilter, refreshSnapshot, snapshot } from "../store/appStore";
import { Btn, PageHeader, Pill, Segmented } from "../ui/primitives";

export function LogsPage() {
  const filtered = () => {
    const f = logFilter();
    return snapshot().logs.filter((l) => f === "all" || l.level === f);
  };

  return (
    <View class="flex-1 px-6 pb-5">
      <PageHeader
        title={t("nav.logs")}
        subtitle="Engine & core event logs"
        right={
          <View class="flex-row items-center gap-2">
            <View class="w-56">
              <Segmented
                items={[
                  { id: "all", label: "ALL" },
                  { id: "info", label: "INFO" },
                  { id: "warn", label: "WARN" },
                  { id: "error", label: "ERR" },
                ]}
                value={logFilter()}
                onSelect={(v) => logFilter.set(v as "all" | "info" | "warn" | "error")}
              />
            </View>
            <Btn
              label="Clear"
              onPress={() => {
                HiclashCore.clearLogs();
                void refreshSnapshot();
              }}
            />
          </View>
        }
      />

      <Scroll class="flex-1 rounded-xl border border-zinc-900/10 bg-[#F7F8FC] p-3 dark:border-white/10 dark:bg-[#101218]">
        <View class="gap-1.5">
          <Each of={filtered()} key={(l) => l.id}>
            {(entry) => (
              <View class="flex-row items-start gap-2.5 rounded-lg px-2 py-1">
                <Text class="w-16 text-[11px] text-zinc-500">{entry().time}</Text>
                <Pill
                  label={entry().level.toUpperCase()}
                  tone={entry().level === "error" ? "rose" : entry().level === "warn" ? "amber" : "green"}
                />
                <Text class="flex-1 text-[11.5px] text-zinc-800 dark:text-zinc-200">{entry().message}</Text>
              </View>
            )}
          </Each>
        </View>
      </Scroll>
    </View>
  );
}
