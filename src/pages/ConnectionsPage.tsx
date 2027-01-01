import { Scroll, Text, View } from "nsh";
import { Input } from "nsh/base";
import { t } from "nsh/i18n";
import { HiclashCore } from "hiclash-native";
import { connSearch, formatBytes, refreshSnapshot, snapshot } from "../store/appStore";
import { Btn, Card, INPUT_CLS, PageHeader, TABULAR_NUMS } from "../ui/primitives";

export function ConnectionsPage() {
  const filtered = () => {
    const q = connSearch().trim().toLowerCase();
    return snapshot().connections.filter(
      (c) =>
        !q ||
        c.target.toLowerCase().includes(q) ||
        c.rule.toLowerCase().includes(q) ||
        c.chain.join(" ").toLowerCase().includes(q),
    );
  };

  return (
    <View class="flex-1 px-6 pb-5">
      <PageHeader
        title={`${t("nav.connections")} (${filtered().length})`}
        subtitle={t("connections.subtitle")}
        right={
          <View class="flex-row items-center gap-2">
            <Input
              value={connSearch()}
              onChange={(e) => connSearch.set(e.value)}
              placeholder={t("connections.search_placeholder")}
              class={`h-8 w-44 rounded-[10px] border border-zinc-900/10 bg-[#F6F7FB] px-3 text-[12.5px] dark:border-white/10 dark:bg-[#191C26] ${INPUT_CLS}`}
            />
            <Btn
              label={t("connections.close_all")}
              variant="danger"
              onPress={() => {
                void HiclashCore.closeAllConnections().then(() => refreshSnapshot());
              }}
            />
          </View>
        }
      />

      <Scroll class="flex-1">
        <If
          when={filtered().length > 0}
          else={
            <Card class="items-center py-12">
              <Text class="text-[12.5px] text-zinc-500 dark:text-zinc-400">{t("connections.empty")}</Text>
            </Card>
          }
        >
          <Card class="gap-0 py-1">
            <Each of={filtered()} key={(c) => c.id}>
              {(conn) => (
                <View class="flex-row items-center justify-between gap-3 border-b border-zinc-900/6 py-2.5 dark:border-white/7">
                  <View class="flex-1 gap-0.5">
                    <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100" style={{ numberOfLines: 1 }}>
                      {conn().target}
                    </Text>
                    <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400" style={{ numberOfLines: 1 }}>
                      {`${conn().rule} · ${conn().chain.join(" → ")}`}
                    </Text>
                  </View>
                  <Text class="text-[11.5px] font-medium text-zinc-500 dark:text-zinc-400">
                    {conn().inbound}
                  </Text>
                  <Text class="w-28 text-right text-[11.5px] text-zinc-600 dark:text-zinc-300" style={TABULAR_NUMS}>
                    {`↑${formatBytes(conn().upload)} ↓${formatBytes(conn().download)}`}
                  </Text>
                  <Btn
                    label={t("common.close")}
                    size="sm"
                    variant="ghost"
                    onPress={() => {
                      void HiclashCore.closeConnection(conn().id).then(() => refreshSnapshot());
                    }}
                  />
                </View>
              )}
            </Each>
          </Card>
        </If>
      </Scroll>
    </View>
  );
}
