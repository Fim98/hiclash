import { Scroll, signal, Text, View } from "nsh";
import { Input } from "nsh/base";
import { t } from "nsh/i18n";
import { HiclashCore } from "hiclash-native";
import {
  applyCdnHost,
  cdnState,
  expandCdnAuto,
  notify,
  preferredHosts,
  probingCdn,
  probeCdnPool,
  restoreCdnBackup,
} from "../store/appStore";
import { Btn, Card, DelayPill, PageHeader, TABULAR_NUMS } from "../ui/primitives";

const newHostInput = signal("");

export function CdnPage() {
  const firstSni = () => cdnState().eligible_nodes[0]?.sni ?? cdnState().eligible_nodes[0]?.server ?? null;

  return (
    <Scroll class="flex-1">
      <View class="gap-3.5 px-6 pb-6">
        <PageHeader
          title={t("nav.cdn")}
          subtitle="Test edge hosts over TLS+SNI to pick the fastest CDN route"
          right={
            <View class="flex-row gap-2">
              <If when={cdnState().has_backup}>
                <Btn label={t("common.restore")} onPress={() => void restoreCdnBackup()} />
              </If>
              <Btn label="Expand CDN-Auto" onPress={() => void expandCdnAuto()} />
              <Btn
                label={probingCdn() ? t("common.testing") : "TLS+SNI Probe"}
                variant="primary"
                disabled={probingCdn()}
                onPress={() => void probeCdnPool(firstSni())}
              />
            </View>
          }
        />

        {/* Add Custom Preferred Host */}
        <View class="flex-row gap-2">
          <Input
            value={newHostInput()}
            onChange={(e) => newHostInput.set(e.value)}
            placeholder="Add preferred host or IP (e.g. icook.hk or 104.16.1.1:443)"
            class="h-9 flex-1 rounded-[10px] border border-zinc-900/10 bg-[#F6F7FB] px-3 text-[12.5px] dark:border-white/10 dark:bg-[#191C26]"
          />
          <Btn
            label="Add Host"
            onPress={() => {
              const raw = newHostInput().trim();
              if (!raw) return;
              void HiclashCore.addPreferredHost(raw)
                .then((res) => {
                  preferredHosts.set(JSON.parse(res));
                  newHostInput.set("");
                  notify("Host added");
                })
                .catch((e) => notify(String(e)));
            }}
          />
        </View>

        <Card class="gap-1">
          <View class="mb-1 flex-row items-center justify-between">
            <Text class="text-[13px] font-semibold text-zinc-900 dark:text-zinc-100">Preferred Host Pool</Text>
            <Text class="text-[12px] font-medium text-[#6C4DFF] dark:text-[#A491FF]" style={TABULAR_NUMS}>
              {cdnState().applied_host ? `Applied: ${cdnState().applied_host}` : "None applied"}
            </Text>
          </View>
          <View>
            <Each of={preferredHosts()} key={(h) => h.host}>
              {(entry) => (
                <View class="flex-row items-center justify-between border-t border-zinc-900/6 py-2.5 dark:border-white/7">
                  <View class="flex-1 flex-row items-center gap-2.5">
                    <Text class="text-[12.5px] font-semibold text-zinc-900 dark:text-zinc-100" style={TABULAR_NUMS}>
                      {`${entry().host}:${entry().port ?? 443}`}
                    </Text>
                    <If when={entry().failed}>
                      <Text class="text-[11.5px] font-medium text-rose-600 dark:text-rose-400">SNI Failed</Text>
                    </If>
                  </View>
                  <View class="flex-row items-center gap-3">
                    <DelayPill ms={entry().latency_ms} />
                    <Btn
                      label={cdnState().applied_host === entry().host ? "Applied" : t("common.apply")}
                      size="sm"
                      variant={cdnState().applied_host === entry().host ? "primary" : "default"}
                      onPress={() => void applyCdnHost(entry().host)}
                    />
                  </View>
                </View>
              )}
            </Each>
          </View>
        </Card>
      </View>
    </Scroll>
  );
}
