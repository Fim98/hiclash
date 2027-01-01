import { Scroll, Text, View } from "nsh";
import { Button, Input } from "nsh/base";
import { t } from "nsh/i18n";
import {
  nodeSearch,
  nodeSort,
  selectedGroup,
  snapshot,
  switchProxyNode,
  testingGroup,
  testGroupNodes,
} from "../store/appStore";
import { Btn, DelayPill, PageHeader, Pill } from "../ui/primitives";

export function ProxiesPage() {
  const currentGroup = () =>
    snapshot().groups.find((g) => g.name === selectedGroup()) ?? snapshot().groups[0] ?? null;

  const filteredNodes = () => {
    const grp = currentGroup();
    if (!grp) return [];
    const q = nodeSearch().trim().toLowerCase();
    const proxyMap = new Map(snapshot().proxies.map((p) => [p.name, p]));
    let list = grp.all
      .filter((name) => !q || name.toLowerCase().includes(q))
      .map((name) => proxyMap.get(name) ?? { name, kind: "Policy", endpoint: "", supported: true, delay_ms: null, delay_error: null });
    if (nodeSort() === "delay") {
      list = [...list].sort((a, b) => (a.delay_ms ?? 99999) - (b.delay_ms ?? 99999));
    }
    return list;
  };

  return (
    <View class="flex-1 px-6 pb-5">
      <PageHeader
        title={t("nav.proxies")}
        subtitle="Select active node per group or run concurrent latency checks"
        right={
          <View class="flex-row items-center gap-2">
            <Input
              value={nodeSearch()}
              onChange={(e) => nodeSearch.set(e.value)}
              placeholder="Search node..."
              class="h-8 w-40 rounded-lg border border-zinc-900/12 bg-white px-2.5 text-xs dark:border-white/12 dark:bg-[#1B1E28]"
            />
            <Btn
              label={nodeSort() === "delay" ? "Latency Sort ✓" : "Default Sort"}
              onPress={() => nodeSort.set(nodeSort() === "delay" ? "default" : "delay")}
            />
            <Btn
              label={testingGroup() ? t("common.testing") : t("common.test_all")}
              variant="primary"
              disabled={testingGroup()}
              onPress={() => {
                const g = currentGroup();
                if (g) void testGroupNodes(g.name);
              }}
            />
          </View>
        }
      />

      {/* Group Tabs */}
      <Scroll horizontal class="mb-3 max-h-10">
        <View class="flex-row gap-2">
          <Each of={snapshot().groups} key={(g) => g.name}>
            {(grp) => {
              const active = () => currentGroup()?.name === grp().name;
              return (
                <Button
                  onPress={() => selectedGroup.set(grp().name)}
                  class={`flex-row items-center gap-1.5 rounded-lg border px-3 py-1.5 ${
                    active()
                      ? "border-[#6C4DFF] bg-[#6C4DFF]/12 dark:bg-[#8E75FF]/18"
                      : "border-zinc-900/10 bg-zinc-100 dark:border-white/10 dark:bg-[#1B1E28]"
                  }`}
                >
                  <Text
                    class={`text-xs font-semibold ${
                      active() ? "text-[#6C4DFF] dark:text-[#A491FF]" : "text-zinc-700 dark:text-zinc-300"
                    }`}
                  >
                    {grp().name}
                  </Text>
                  <Pill label={grp().group_type} />
                </Button>
              );
            }}
          </Each>
        </View>
      </Scroll>

      {/* Node Grid */}
      <Scroll class="flex-1">
        <If
          when={filteredNodes().length > 0}
          else={
            <View class="items-center justify-center py-16">
              <Text class="text-xs text-zinc-500 dark:text-zinc-400">
                {snapshot().running ? "No matching nodes in this group" : "Start core to load proxy groups"}
              </Text>
            </View>
          }
        >
          <View class="flex-row flex-wrap gap-2.5 pb-4">
            <Each of={filteredNodes()} key={(n) => n.name}>
              {(node) => {
                const isSel = () => currentGroup()?.now === node().name;
                return (
                  <Button
                    onPress={() => {
                      const g = currentGroup();
                      if (g) void switchProxyNode(g.name, node().name);
                    }}
                    class={`w-56 gap-2 rounded-xl border p-3 ${
                      isSel()
                        ? "border-[#6C4DFF] bg-[#6C4DFF]/10 dark:bg-[#8E75FF]/16"
                        : "border-zinc-900/10 bg-zinc-100/80 hover:bg-zinc-200/70 dark:border-white/10 dark:bg-[#1B1E28]"
                    }`}
                  >
                    <View class="flex-row items-center justify-between gap-2">
                      <Text class="flex-1 text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100" style={{ numberOfLines: 1 }}>
                        {node().name}
                      </Text>
                      <If when={isSel()}>
                        <Pill label="Active" tone="accent" />
                      </If>
                    </View>
                    <View class="flex-row items-center justify-between">
                      <Text class="text-[11px] text-zinc-500 dark:text-zinc-400">{node().kind}</Text>
                      <DelayPill ms={node().delay_ms} />
                    </View>
                  </Button>
                );
              }}
            </Each>
          </View>
        </If>
      </Scroll>
    </View>
  );
}
