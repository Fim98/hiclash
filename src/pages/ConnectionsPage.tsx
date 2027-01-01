import { Scroll, Text, View } from "nsh";
import { Input } from "nsh/base";
import { t } from "nsh/i18n";
import { HiclashCore } from "hiclash-native";
import { connSearch, formatBytes, refreshSnapshot, snapshot } from "../store/appStore";
import { Btn, Card, PageHeader, Pill } from "../ui/primitives";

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
        subtitle="Active TCP/UDP sessions through Mihomo"
        right={
          <View class="flex-row items-center gap-2">
            <Input
              value={connSearch()}
              onChange={(e) => connSearch.set(e.value)}
              placeholder="Filter target or rule..."
              class="h-8 w-44 rounded-lg border border-zinc-900/12 bg-white px-2.5 text-xs dark:border-white/12 dark:bg-[#1B1E28]"
            />
            <Btn
              label="Close All"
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
              <Text class="text-xs text-zinc-500 dark:text-zinc-400">No active connections</Text>
            </Card>
          }
        >
          <View class="gap-2 pb-4">
            <Each of={filtered()} key={(c) => c.id}>
              {(conn) => (
                <View class="flex-row items-center justify-between gap-3 rounded-xl border border-zinc-900/8 bg-zinc-100/80 px-3.5 py-2.5 dark:border-white/8 dark:bg-[#1B1E28]">
                  <View class="flex-1 gap-0.5">
                    <Text class="text-xs font-semibold text-zinc-900 dark:text-zinc-100" style={{ numberOfLines: 1 }}>
                      {conn().target}
                    </Text>
                    <Text class="text-[11px] text-zinc-500 dark:text-zinc-400" style={{ numberOfLines: 1 }}>
                      {`${conn().rule} · ${conn().chain.join(" → ")}`}
                    </Text>
                  </View>
                  <Pill label={conn().inbound} />
                  <Text class="w-28 text-right text-[11px] text-zinc-600 dark:text-zinc-300">
                    {`↑${formatBytes(conn().upload)} ↓${formatBytes(conn().download)}`}
                  </Text>
                  <Btn
                    label="Close"
                    size="sm"
                    onPress={() => {
                      void HiclashCore.closeConnection(conn().id).then(() => refreshSnapshot());
                    }}
                  />
                </View>
              )}
            </Each>
          </View>
        </If>
      </Scroll>
    </View>
  );
}
