import { Scroll, Text, View } from "nsh";
import { t } from "nsh/i18n";
import { ruleFilter, snapshot } from "../store/appStore";
import { PageHeader, Pill, Segmented } from "../ui/primitives";

export function RulesPage() {
  const filtered = () => {
    const f = ruleFilter();
    return snapshot().rules.filter((r) => f === "all" || r.rule_type === f);
  };

  return (
    <View class="flex-1 px-6 pb-5">
      <PageHeader
        title={`${t("nav.rules")} (${filtered().length})`}
        subtitle="Active routing rules in priority order"
        right={
          <View class="w-80">
            <Segmented
              items={[
                { id: "all", label: "ALL" },
                { id: "GEOSITE", label: "GEOSITE" },
                { id: "DOMAIN-SUFFIX", label: "DOMAIN" },
                { id: "GEOIP", label: "GEOIP" },
              ]}
              value={ruleFilter()}
              onSelect={(v) => ruleFilter.set(v)}
            />
          </View>
        }
      />

      <Scroll class="flex-1">
        <View class="gap-1.5 pb-4">
          <Each of={filtered()} key={(r) => r.index}>
            {(rule) => (
              <View class="flex-row items-center justify-between gap-3 rounded-xl border border-zinc-900/8 bg-zinc-100/80 px-3.5 py-2 dark:border-white/8 dark:bg-[#1B1E28]">
                <View class="flex-1 flex-row items-center gap-2.5">
                  <Text class="w-8 text-[11px] text-zinc-500">{`#${rule().index}`}</Text>
                  <Pill label={rule().rule_type} />
                  <Text class="flex-1 text-xs font-medium text-zinc-900 dark:text-zinc-100" style={{ numberOfLines: 1 }}>
                    {rule().payload || "*"}
                  </Text>
                </View>
                <Pill label={rule().target} tone={rule().target === "DIRECT" ? "green" : "accent"} />
              </View>
            )}
          </Each>
        </View>
      </Scroll>
    </View>
  );
}
