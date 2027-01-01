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
import {
  Btn,
  DelayPill,
  INPUT_CLS,
  INTERACTIVE_TRANSITION,
  PageHeader,
  SQUIRCLE,
} from "../ui/primitives";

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
        subtitle={t("proxies.subtitle")}
        right={
          <View class="flex-row items-center gap-2">
            <Input
              value={nodeSearch()}
              onChange={(e) => nodeSearch.set(e.value)}
              placeholder={t("proxies.search_placeholder")}
              class={`h-8 w-44 rounded-[10px] border border-zinc-900/10 bg-[#F6F7FB] px-3 text-[12.5px] dark:border-white/10 dark:bg-[#191C26] ${INPUT_CLS}`}
            />
            <Btn
              label={nodeSort() === "delay" ? t("proxies.sort_latency") : t("proxies.sort_default")}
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
      <Scroll horizontal class="mb-3.5 max-h-10">
        <View class="flex-row gap-2">
          <Each of={snapshot().groups} key={(g) => g.name}>
            {(grp) => {
              const active = () => currentGroup()?.name === grp().name;
              return (
                <Button
                  onPress={() => selectedGroup.set(grp().name)}
                  class={`flex-row items-center gap-1.5 rounded-[10px] border px-3 py-1.5 ${
                    active()
                      ? "border-[#6C4DFF]/50 bg-[#6C4DFF]/10 dark:border-[#8E75FF]/50 dark:bg-[#8E75FF]/16"
                      : "border-zinc-900/7 bg-[#F6F7FB] hover:bg-zinc-200/60 dark:border-white/8 dark:bg-[#191C26] dark:hover:bg-[#222635]"
                  }`}
                  style={[SQUIRCLE, INTERACTIVE_TRANSITION]}
                >
                  <Text
                    class={`text-[12.5px] font-semibold ${
                      active() ? "text-[#6C4DFF] dark:text-[#A491FF]" : "text-zinc-800 dark:text-zinc-200"
                    }`}
                  >
                    {grp().name}
                  </Text>
                  <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400">
                    {grp().group_type}
                  </Text>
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
              <Text class="text-[12.5px] text-zinc-500 dark:text-zinc-400">
                {snapshot().running ? t("proxies.empty_running") : t("proxies.empty_stopped")}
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
                    class={`w-56 gap-2 rounded-[14px] border p-3.5 active:scale-[0.99] ${
                      isSel()
                        ? "border-[#6C4DFF]/60 bg-[#6C4DFF]/8 dark:border-[#8E75FF]/60 dark:bg-[#8E75FF]/14"
                        : "border-zinc-900/7 bg-[#F6F7FB] hover:bg-zinc-200/55 dark:border-white/8 dark:bg-[#191C26] dark:hover:bg-[#212533]"
                    }`}
                    style={[SQUIRCLE, INTERACTIVE_TRANSITION]}
                  >
                    <View class="flex-row items-center justify-between gap-2">
                      <Text
                        class={`flex-1 text-[12.5px] font-semibold ${
                          isSel() ? "text-[#6C4DFF] dark:text-[#A491FF]" : "text-zinc-900 dark:text-zinc-100"
                        }`}
                        style={{ numberOfLines: 1 }}
                      >
                        {node().name}
                      </Text>
                      <If when={isSel()}>
                        <View class="h-2 w-2 rounded-full bg-[#6C4DFF] dark:bg-[#A491FF]" />
                      </If>
                    </View>
                    <View class="flex-row items-center justify-between">
                      <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400">{node().kind}</Text>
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
