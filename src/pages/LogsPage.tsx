import { Scroll, Text, View } from "nsh";
import { t } from "nsh/i18n";
import { HiclashCore } from "hiclash-native";
import { logFilter, refreshSnapshot, snapshot } from "../store/appStore";
import { Btn, PageHeader, Pill, Segmented, SQUIRCLE, TABULAR_NUMS } from "../ui/primitives";

export function LogsPage() {
  const filtered = () => {
    const f = logFilter();
    return snapshot().logs.filter((l) => f === "all" || l.level === f);
  };

  return (
    <View class="flex-1 px-6 pb-5">
      <PageHeader
        title={t("nav.logs")}
        subtitle={t("logs.subtitle")}
        right={
          <View class="flex-row items-center gap-2">
            <View class="w-56">
              <Segmented
                items={[
                  { id: "all", label: t("logs.level_all") },
                  { id: "info", label: t("logs.level_info") },
                  { id: "warn", label: t("logs.level_warn") },
                  { id: "error", label: t("logs.level_error") },
                ]}
                value={logFilter()}
                onSelect={(v) => logFilter.set(v as "all" | "info" | "warn" | "error")}
              />
            </View>
            <Btn
              label={t("common.clear")}
              onPress={() => {
                HiclashCore.clearLogs();
                void refreshSnapshot();
              }}
            />
          </View>
        }
      />

      <Scroll
        class="flex-1 rounded-2xl border border-zinc-900/7 bg-[#F6F7FB] p-3.5 dark:border-white/8 dark:bg-[#191C26]"
        style={SQUIRCLE}
      >
        <View class="gap-1">
          <Each of={filtered()} key={(l) => l.id}>
            {(entry) => (
              <View class="flex-row items-center gap-2.5 border-b border-zinc-900/5 px-1.5 py-1.5 dark:border-white/5">
                <Text class="w-16 text-[11.5px] text-zinc-500 dark:text-zinc-400" style={TABULAR_NUMS}>
                  {entry().time}
                </Text>
                <Pill
                  label={entry().level.toUpperCase()}
                  tone={entry().level === "error" ? "rose" : entry().level === "warn" ? "amber" : "green"}
                />
                <Text class="flex-1 text-[12px] text-zinc-800 dark:text-zinc-200">{entry().message}</Text>
              </View>
            )}
          </Each>
        </View>
      </Scroll>
    </View>
  );
}
