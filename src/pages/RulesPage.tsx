import { Scroll, Text, View } from "nsh";
import { t } from "nsh/i18n";
import { ruleFilter, snapshot } from "../store/appStore";
import { Card, PageHeader, Segmented, TABULAR_NUMS } from "../ui/primitives";

export function RulesPage() {
  const filtered = () => {
    const f = ruleFilter();
    return snapshot().rules.filter((r) => f === "all" || r.rule_type === f);
  };

  return (
    <View class="flex-1 px-6 pb-5">
      <PageHeader
        title={`${t("nav.rules")} (${filtered().length})`}
        subtitle={t("rules.subtitle")}
        right={
          <View class="w-80">
            <Segmented
              items={[
                { id: "all", label: t("rules.type_all") },
                { id: "GEOSITE", label: t("rules.type_geosite") },
                { id: "DOMAIN-SUFFIX", label: t("rules.type_domain") },
                { id: "GEOIP", label: t("rules.type_geoip") },
              ]}
              value={ruleFilter()}
              onSelect={(v) => ruleFilter.set(v)}
            />
          </View>
        }
      />

      <Scroll class="flex-1">
        <Card class="gap-0 py-1">
          <Each of={filtered()} key={(r) => r.index}>
            {(rule) => (
              <View class="flex-row items-center justify-between gap-3 border-b border-zinc-900/6 py-2 dark:border-white/7">
                <View class="flex-1 flex-row items-center gap-3">
                  <Text class="w-9 text-[11.5px] text-zinc-400 dark:text-zinc-500" style={TABULAR_NUMS}>
                    {`#${rule().index}`}
                  </Text>
                  <Text class="w-28 text-[11.5px] font-medium text-zinc-500 dark:text-zinc-400">
                    {rule().rule_type}
                  </Text>
                  <Text class="flex-1 text-[12.5px] font-medium text-zinc-900 dark:text-zinc-100" style={{ numberOfLines: 1 }}>
                    {rule().payload || "*"}
                  </Text>
                </View>
                <Text
                  class={`text-[12px] font-semibold ${
                    rule().target === "DIRECT"
                      ? "text-emerald-600 dark:text-emerald-400"
                      : "text-[#6C4DFF] dark:text-[#A491FF]"
                  }`}
                >
                  {rule().target}
                </Text>
              </View>
            )}
          </Each>
        </Card>
      </Scroll>
    </View>
  );
}
