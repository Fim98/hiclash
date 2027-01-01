import { Scroll, signal, Text, View } from "nsh";
import { Input } from "nsh/base";
import { t } from "nsh/i18n";
import { HiclashCore } from "hiclash-native";
import {
  activateProfile,
  customNodes,
  importProfileInput,
  notify,
  refreshAllProfiles,
  refreshAuxData,
  refreshProfile,
  refreshSnapshot,
  saveConfigYaml,
  snapshot,
  yamlDraft,
  yamlEditorOpen,
} from "../store/appStore";
import { Btn, Card, INPUT_CLS, PageHeader, ProgressBar, SQUIRCLE, TABULAR_NUMS } from "../ui/primitives";

const importText = signal("");
const importName = signal("");

export function ProfilesPage() {
  return (
    <Scroll class="flex-1">
      <View class="gap-3.5 px-6 pb-6">
        <PageHeader
          title={t("nav.profiles")}
          subtitle={t("profiles.subtitle")}
          right={
            <View class="flex-row gap-2">
              <Btn label={t("profiles.update_all")} onPress={() => void refreshAllProfiles()} />
              <Btn
                label={yamlEditorOpen() ? t("common.close") : t("profiles.edit_config")}
                onPress={() => yamlEditorOpen.set(!yamlEditorOpen())}
              />
            </View>
          }
        />

        {/* Import Bar */}
        <View class="flex-row gap-2">
          <Input
            value={importName()}
            onChange={(e) => importName.set(e.value)}
            placeholder={t("profiles.name_placeholder")}
            class={`h-9 w-36 rounded-[10px] border border-zinc-900/10 bg-[#F6F7FB] px-3 text-[12.5px] dark:border-white/10 dark:bg-[#191C26] ${INPUT_CLS}`}
          />
          <Input
            value={importText()}
            onChange={(e) => importText.set(e.value)}
            placeholder={t("profiles.url_placeholder")}
            class={`h-9 flex-1 rounded-[10px] border border-zinc-900/10 bg-[#F6F7FB] px-3 text-[12.5px] dark:border-white/10 dark:bg-[#191C26] ${INPUT_CLS}`}
          />
          <Btn
            label={t("common.import")}
            variant="primary"
            onPress={() => {
              const raw = importText().trim();
              if (!raw) return notify(t("toast.enter_url_first"));
              void importProfileInput(importName().trim(), raw).then(() => {
                importText.set("");
                importName.set("");
              });
            }}
          />
        </View>

        {/* Inline YAML Editor */}
        <If when={yamlEditorOpen()}>
          <Card class="gap-2.5">
            <View class="flex-row items-center justify-between">
              <Text class="text-[13px] font-semibold text-zinc-900 dark:text-zinc-100">config.yaml</Text>
              <View class="flex-row gap-2">
                <Btn label={t("common.cancel")} size="sm" onPress={() => yamlEditorOpen.set(false)} />
                <Btn label={t("common.save")} size="sm" variant="primary" onPress={() => void saveConfigYaml(yamlDraft())} />
              </View>
            </View>
            <Input
              multiline
              value={yamlDraft()}
              onChange={(e) => yamlDraft.set(e.value)}
              class={`h-64 rounded-xl border border-zinc-900/8 bg-white p-3 text-[12px] dark:border-white/8 dark:bg-[#11131A] ${INPUT_CLS}`}
              style={SQUIRCLE}
            />
          </Card>
        </If>

        {/* Profile Cards */}
        <View class="flex-row flex-wrap gap-3.5">
          <Each of={snapshot().profiles} key={(p) => p.id}>
            {(prof) => {
              const active = () => prof().id === snapshot().active_profile_id;
              const pct = () => {
                const tot = prof().total_quota ?? 0;
                if (tot <= 0) return 0;
                return Math.min(100, Math.round((((prof().upload_used ?? 0) + (prof().download_used ?? 0)) / tot) * 100));
              };
              return (
                <Card
                  class={`w-72 gap-2.5 ${active() ? "border-[#6C4DFF]/55 bg-[#6C4DFF]/6 dark:border-[#8E75FF]/55 dark:bg-[#8E75FF]/10" : ""}`}
                >
                  <View class="flex-row items-center justify-between gap-2">
                    <Text
                      class="flex-1 text-[13.5px] font-bold text-zinc-900 dark:text-zinc-100"
                      style={{ numberOfLines: 1, letterSpacing: -0.2 }}
                    >
                      {prof().id === "custom-nodes" && prof().name === "Custom Nodes"
                        ? t("profiles.custom_group_name")
                        : prof().name}
                    </Text>
                    <If
                      when={active()}
                      else={<Btn label={t("common.activate")} size="sm" onPress={() => void activateProfile(prof().id)} />}
                    >
                      <View class="flex-row items-center gap-1.5">
                        <View class="h-1.5 w-1.5 rounded-full bg-[#6C4DFF] dark:bg-[#A491FF]" />
                        <Text class="text-[11.5px] font-semibold text-[#6C4DFF] dark:text-[#A491FF]">
                          {t("common.active")}
                        </Text>
                      </View>
                    </If>
                  </View>
                  <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400" style={{ numberOfLines: 1 }}>
                    {prof().url ?? t("profiles.local_config")}
                  </Text>
                  <ProgressBar percent={pct()} />
                  <View class="flex-row items-center justify-between pt-0.5">
                    <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400" style={TABULAR_NUMS}>
                      {t("profiles.summary", {
                        nodes: String(prof().node_count),
                        rules: String(prof().rule_count),
                      })}
                    </Text>
                    <View class="flex-row items-center gap-1.5">
                      <If when={Boolean(prof().url)}>
                        <Btn
                          label={t("common.refresh")}
                          size="sm"
                          variant="ghost"
                          onPress={() => void refreshProfile(prof().id)}
                        />
                      </If>
                      <If when={!active() && snapshot().profiles.length > 1}>
                        <Btn
                          label={t("common.delete")}
                          size="sm"
                          variant="danger"
                          onPress={() => {
                            void HiclashCore.deleteProfile(prof().id)
                              .then(() => Promise.all([refreshSnapshot(), refreshAuxData()]))
                              .catch((e) => notify(String(e)));
                          }}
                        />
                      </If>
                    </View>
                  </View>
                </Card>
              );
            }}
          </Each>
        </View>

        {/* Custom Direct Nodes (hairline-divided inside card, zero nested boxes) */}
        <Card class="gap-1">
          <View class="mb-1 flex-row items-center justify-between">
            <Text class="text-[13px] font-semibold text-zinc-900 dark:text-zinc-100" style={TABULAR_NUMS}>
              {t("profiles.custom_nodes", { count: String(customNodes().length) })}
            </Text>
            <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400">{t("profiles.custom_nodes_hint")}</Text>
          </View>
          <If
            when={customNodes().length > 0}
            else={<Text class="py-2 text-[12px] text-zinc-500 dark:text-zinc-400">{t("profiles.custom_nodes_empty")}</Text>}
          >
            <View>
              <Each of={customNodes()} key={(n) => n.id}>
                {(node) => (
                  <View class="flex-row items-center justify-between border-t border-zinc-900/6 py-2.5 dark:border-white/7">
                    <View class="gap-0.5">
                      <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100">{node().name}</Text>
                      <Text class="text-[11.5px] text-zinc-500 dark:text-zinc-400" style={TABULAR_NUMS}>
                        {`${node().kind.toUpperCase()} · ${node().server}:${node().port}`}
                      </Text>
                    </View>
                    <Btn
                      label={t("common.remove")}
                      size="sm"
                      variant="danger"
                      onPress={() => {
                        void HiclashCore.deleteCustomNode(node().id).then(() => refreshAuxData());
                      }}
                    />
                  </View>
                )}
              </Each>
            </View>
          </If>
        </Card>
      </View>
    </Scroll>
  );
}
