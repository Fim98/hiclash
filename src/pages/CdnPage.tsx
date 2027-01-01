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
import { Btn, Card, DelayPill, PageHeader, Pill } from "../ui/primitives";

const newHostInput = signal("");

export function CdnPage() {
  const firstSni = () => cdnState().eligible_nodes[0]?.sni ?? cdnState().eligible_nodes[0]?.server ?? null;

  return (
    <Scroll class="flex-1">
      <View class="gap-3.5 px-6 pb-6">
        <PageHeader
          title={t("nav.cdn")}
          subtitle="Rust tokio + rustls bounded-concurrency TLS+SNI certificate verification probe"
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
            class="h-9 flex-1 rounded-lg border border-zinc-900/12 bg-white px-2.5 text-xs dark:border-white/12 dark:bg-[#1B1E28]"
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

        <Card class="gap-2">
          <View class="flex-row items-center justify-between pb-1">
            <Text class="text-xs font-semibold text-zinc-900 dark:text-zinc-100">Preferred Host Pool</Text>
            <Pill label={`Applied: ${cdnState().applied_host ?? "None"}`} tone="accent" />
          </View>
          <View class="gap-1.5">
            <Each of={preferredHosts()} key={(h) => h.host}>
              {(entry) => (
                <View class="flex-row items-center justify-between rounded-xl border border-zinc-900/8 bg-white px-3 py-2 dark:border-white/8 dark:bg-[#14161D]">
                  <View class="flex-1 flex-row items-center gap-2">
                    <Text class="text-xs font-semibold text-zinc-900 dark:text-zinc-100">
                      {`${entry().host}:${entry().port ?? 443}`}
                    </Text>
                    <If when={entry().failed}>
                      <Pill label="SNI Failed" tone="rose" />
                    </If>
                  </View>
                  <View class="flex-row items-center gap-2.5">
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
