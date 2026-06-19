import { useEffect, useMemo, useState } from "react";
import { useMutation, useQuery } from "@tanstack/react-query";
import { ArrowLeft, Briefcase, Coins, Send, ShieldAlert, Snowflake, Store, UserRound, Wallet } from "lucide-react";
import { Link, useParams } from "react-router-dom";
import { useAuth } from "../auth/auth-context";
import { queryClient } from "../../lib/query-client";
import { callRpc } from "../../lib/rpc";
import type { RemittanceEntry, UserDetailResponse } from "../../lib/types";
import { formatDateTime, formatMoney, parseError } from "../../lib/utils";
import { ActionError, Badge, DataCell, DataRow, DataTable, DetailCard, DetailGrid, DetailItem, EmptyState, Modal, Panel, QueryState, StatCard, TableShell } from "../../components/ui";
import {
  RemittanceDetailModal,
  remittanceRecipientName,
  remittanceStatusLabel,
  remittanceStatusTone,
} from "../remittances/remittances-page";

type UserActionDialog =
  | { type: "freeze" }
  | { type: "unfreeze" }
  | { type: "status"; nextStatus: "active" | "suspended" }
  | { type: "role" }
  | { type: "balance" }
  | null;

export function UserDetailPage() {
  const { userId = "" } = useParams();
  const { role } = useAuth();
  const [actionError, setActionError] = useState<string | null>(null);
  const [dialog, setDialog] = useState<UserActionDialog>(null);
  const [selectedRemittance, setSelectedRemittance] = useState<RemittanceEntry | null>(null);

  const query = useQuery({
    queryKey: ["user-detail", userId],
    enabled: Boolean(userId),
    queryFn: () =>
      callRpc<UserDetailResponse>("support_get_user_details", {
        p_user_id: userId,
      }),
  });

  const refreshQueries = async () => {
    await Promise.all([
      queryClient.invalidateQueries({ queryKey: ["users"] }),
      queryClient.invalidateQueries({ queryKey: ["transactions"] }),
      queryClient.invalidateQueries({ queryKey: ["agents"] }),
      queryClient.invalidateQueries({ queryKey: ["merchants"] }),
      queryClient.invalidateQueries({ queryKey: ["user-detail", userId] }),
    ]);
  };

  const freezeMutation = useMutation({
    mutationFn: (reason: string) =>
      callRpc("support_freeze_wallet", {
        p_user_id: userId,
        p_reason: reason,
      }),
    onSuccess: async () => {
      setActionError(null);
      setDialog(null);
      await refreshQueries();
    },
    onError: (error) => setActionError(parseError(error)),
  });

  const unfreezeMutation = useMutation({
    mutationFn: (reason: string) =>
      callRpc("support_unfreeze_wallet", {
        p_user_id: userId,
        p_reason: reason,
      }),
    onSuccess: async () => {
      setActionError(null);
      setDialog(null);
      await refreshQueries();
    },
    onError: (error) => setActionError(parseError(error)),
  });

  const statusMutation = useMutation({
    mutationFn: (payload: { nextStatus: string; reason: string }) =>
      callRpc("admin_update_user_status", {
        p_user_id: userId,
        p_new_status: payload.nextStatus,
        p_reason: payload.reason,
      }),
    onSuccess: async () => {
      setActionError(null);
      setDialog(null);
      await refreshQueries();
    },
    onError: (error) => setActionError(parseError(error)),
  });

  const roleMutation = useMutation({
    mutationFn: (payload: { nextRole: string; reason: string }) =>
      callRpc("admin_update_user_role", {
        p_user_id: userId,
        p_new_role: payload.nextRole,
        p_reason: payload.reason,
      }),
    onSuccess: async () => {
      setActionError(null);
      setDialog(null);
      await refreshQueries();
    },
    onError: (error) => setActionError(parseError(error)),
  });

  const balanceMutation = useMutation({
    mutationFn: (payload: { amount: number; reason: string }) =>
      callRpc("admin_adjust_wallet_balance", {
        p_user_id: userId,
        p_amount: payload.amount,
        p_reason: payload.reason,
      }),
    onSuccess: async () => {
      setActionError(null);
      setDialog(null);
      await refreshQueries();
    },
    onError: (error) => setActionError(parseError(error)),
  });

  const data = query.data;
  const profile = data?.profile;
  const wallet = data?.wallet;
  const transactions = data?.transactions ?? [];
  const remittances = data?.remittances ?? [];
  const agent = data?.agent;
  const merchant = data?.merchant;
  const isAdmin = role === "admin";
  const isFrozen = wallet?.is_frozen ?? false;
  const currentStatus = normalizeStatus(profile?.status);

  const summaryCards = useMemo(
    () => [
      {
        label: "Solde",
        value: formatMoney(wallet?.balance ?? 0),
        hint: wallet?.currency ?? "XAF",
      },
      {
        label: "Transactions récentes",
        value: String(transactions.length),
        hint: "20 dernières opérations max",
      },
      {
        label: "Wallet",
        value: isFrozen ? "Gelé" : "Actif",
        hint: wallet ? "État opérationnel" : "Wallet introuvable",
      },
      {
        label: "Rôle",
        value: roleLabel(profile?.role),
        hint: `KYC ${profile?.kyc_tier ?? "tier1"}`,
      },
    ],
    [isFrozen, profile?.kyc_tier, profile?.role, transactions.length, wallet],
  );

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="space-y-2">
          <Link
            to="/users"
            className="inline-flex items-center gap-2 text-sm text-slate-400 transition hover:text-white"
          >
            <ArrowLeft className="size-4" />
            Retour aux utilisateurs
          </Link>
          <div>
            <h2 className="text-2xl font-semibold text-white">
              {profile?.full_name?.trim() || "Utilisateur"}
            </h2>
            <p className="mt-1 text-sm text-slate-400">
              {profile?.phone || "Téléphone indisponible"}
            </p>
          </div>
        </div>
        <div className="flex flex-wrap gap-2">
          <Badge tone={currentStatus === "active" ? "success" : "danger"}>
            {currentStatus === "active" ? "Actif" : "Suspendu"}
          </Badge>
          <Badge tone={isFrozen ? "warning" : "info"}>
            {isFrozen ? "Wallet gelé" : "Wallet disponible"}
          </Badge>
        </div>
      </div>

      <QueryState isLoading={query.isLoading} error={query.error?.message} />

      {!query.isLoading && !query.error && !data && (
        <EmptyState
          title="Utilisateur introuvable"
          message="Le détail du compte n’a pas pu être chargé."
        />
      )}

      {data && profile && (
        <>
          <ActionError message={actionError} />

          <div className="grid gap-4 xl:grid-cols-4">
            {summaryCards.map((item) => (
              <StatCard
                key={item.label}
                label={item.label}
                value={item.value}
                hint={item.hint}
              />
            ))}
          </div>

          <div className="grid gap-6 xl:grid-cols-[1.6fr_1fr]">
            <div className="space-y-6">
              <Panel title="Vue compte" subtitle="Profil, wallet et rattachements métier.">
                <div className="space-y-6">
                  <DetailCard title="Profil">
                    <DetailGrid>
                      <DetailItem label="Nom complet" value={profile.full_name || "—"} />
                      <DetailItem label="Téléphone" value={profile.phone || "—"} />
                      <DetailItem label="Email" value={profile.email || "—"} />
                      <DetailItem label="Rôle" value={roleLabel(profile.role)} />
                      <DetailItem label="Tier KYC" value={profile.kyc_tier || "tier1"} />
                      <DetailItem
                        label="Créé le"
                        value={formatDateTime(profile.created_at)}
                      />
                      <DetailItem
                        label="Statut"
                        value={
                          <Badge
                            tone={
                              currentStatus === "active" ? "success" : "danger"
                            }
                          >
                            {currentStatus}
                          </Badge>
                        }
                      />
                      <DetailItem label="Identifiant" value={profile.id} className="sm:col-span-2" />
                    </DetailGrid>
                  </DetailCard>

                  {wallet && (
                    <DetailCard title="Wallet" subtitle="État, solde et verrouillage.">
                      <DetailGrid>
                        <DetailItem label="Solde" value={formatMoney(wallet.balance)} />
                        <DetailItem
                          label="Solde bloqué"
                          value={formatMoney(wallet.locked_balance ?? 0)}
                        />
                        <DetailItem
                          label="Gel"
                          value={wallet.is_frozen ? "Oui" : "Non"}
                        />
                        <DetailItem label="Devise" value={wallet.currency || "XAF"} />
                        <DetailItem
                          label="Mis à jour"
                          value={
                            wallet.updated_at
                              ? formatDateTime(wallet.updated_at)
                              : "—"
                          }
                        />
                        <DetailItem label="Wallet ID" value={wallet.id} className="sm:col-span-2" />
                      </DetailGrid>
                    </DetailCard>
                  )}

                  {agent && (
                    <DetailCard
                      title="Fiche agent"
                      subtitle="Données terrain et configuration de commission."
                    >
                      <DetailGrid>
                        <DetailItem label="Boutique" value={agent.shop_name || "—"} />
                        <DetailItem label="Quartier" value={agent.district || "—"} />
                        <DetailItem label="Adresse" value={agent.address || "—"} />
                        <DetailItem
                          label="Commission cumulée"
                          value={formatMoney(agent.commission_balance ?? 0)}
                        />
                        <DetailItem
                          label="Taux"
                          value={`${agent.commission_rate ?? 0.5}%`}
                        />
                        <DetailItem
                          label="Statut agent"
                          value={agent.status || "pending"}
                        />
                        <DetailItem
                          label="Activité"
                          value={agent.is_active ? "Active" : "Inactive"}
                        />
                        <DetailItem
                          label="Créé le"
                          value={
                            agent.created_at ? formatDateTime(agent.created_at) : "—"
                          }
                        />
                      </DetailGrid>
                    </DetailCard>
                  )}

                  {merchant && (
                    <DetailCard
                      title="Fiche marchand"
                      subtitle="Code public, encaissement et paramétrage marchand."
                    >
                      <DetailGrid>
                        <DetailItem
                          label="Nom commercial"
                          value={merchant.business_name || "—"}
                        />
                        <DetailItem label="Catégorie" value={merchant.category || "—"} />
                        <DetailItem
                          label="Code public"
                          value={merchant.public_code || merchant.qr_code || "—"}
                        />
                        <DetailItem
                          label="Taux de commission"
                          value={`${merchant.commission_rate ?? 0.5}%`}
                        />
                        <DetailItem
                          label="Statut marchand"
                          value={merchant.status || "pending"}
                        />
                        <DetailItem
                          label="Activité"
                          value={merchant.is_active ? "Active" : "Inactive"}
                        />
                      </DetailGrid>
                    </DetailCard>
                  )}
                </div>
              </Panel>

              <Panel
                title="Transactions récentes"
                subtitle="20 dernières opérations visibles par le support."
              >
                {transactions.length === 0 ? (
                  <EmptyState
                    title="Aucune transaction"
                    message="Ce compte n’a pas encore d’historique transactionnel visible."
                  />
                ) : (
                  <TableShell>
                    <DataTable
                      headers={[
                        "Référence",
                        "Type",
                        "Statut",
                        "Montant",
                        "Contrepartie",
                        "Date",
                      ]}
                    >
                      {transactions.map((item) => (
                        <DataRow key={item.id}>
                          <DataCell>
                            <div className="font-semibold text-white">
                              {item.reference || "—"}
                            </div>
                            <div className="mt-1 text-xs text-slate-500">{item.id}</div>
                          </DataCell>
                          <DataCell>{item.type}</DataCell>
                          <DataCell>
                            <Badge
                              tone={
                                item.status === "completed"
                                  ? "success"
                                  : item.status === "pending"
                                    ? "warning"
                                    : "danger"
                              }
                            >
                              {item.status}
                            </Badge>
                          </DataCell>
                          <DataCell>
                            {formatMoney(item.amount)}
                            <div className="mt-1 text-xs text-slate-500">
                              Frais {formatMoney(item.fees)}
                            </div>
                          </DataCell>
                          <DataCell>
                            {item.sender_name || item.sender_phone || "—"}
                            <div className="mt-1 text-xs text-slate-500">
                              {item.receiver_name || item.receiver_phone || "—"}
                            </div>
                          </DataCell>
                          <DataCell>{formatDateTime(item.created_at)}</DataCell>
                        </DataRow>
                      ))}
                    </DataTable>
                  </TableShell>
                )}
              </Panel>

              <Panel
                title="Transferts internationaux"
                subtitle="20 derniers transferts envoyés par ce compte (remittances)."
              >
                {remittances.length === 0 ? (
                  <EmptyState
                    title="Aucun transfert international"
                    message="Ce compte n’a pas encore envoyé de transfert transfrontalier."
                  />
                ) : (
                  <TableShell>
                    <DataTable
                      headers={[
                        "Référence",
                        "Statut",
                        "Corridor",
                        "Montant",
                        "Bénéficiaire",
                        "Date",
                        "Détail",
                      ]}
                    >
                      {remittances.map((item) => (
                        <DataRow key={item.id}>
                          <DataCell>
                            <div className="font-semibold text-white">
                              {item.reference || "—"}
                            </div>
                            <div className="mt-1 text-xs text-slate-500">{item.id}</div>
                          </DataCell>
                          <DataCell>
                            <Badge tone={remittanceStatusTone(item.status)}>
                              {remittanceStatusLabel(item.status)}
                            </Badge>
                          </DataCell>
                          <DataCell>
                            {item.send_country} → {item.receive_country}
                          </DataCell>
                          <DataCell>
                            {formatMoney(item.total_charged ?? 0)} {item.send_currency}
                            <div className="mt-1 text-xs text-slate-500">
                              Reçu {formatMoney(item.receive_amount ?? 0)}{" "}
                              {item.receive_currency}
                            </div>
                          </DataCell>
                          <DataCell>{remittanceRecipientName(item)}</DataCell>
                          <DataCell>{formatDateTime(item.created_at)}</DataCell>
                          <DataCell className="w-28">
                            <button
                              className="button-secondary w-full"
                              onClick={() => setSelectedRemittance(item)}
                            >
                              Ouvrir
                            </button>
                          </DataCell>
                        </DataRow>
                      ))}
                    </DataTable>
                  </TableShell>
                )}
              </Panel>
            </div>

            <div className="space-y-6">
              <Panel
                title="Actions"
                subtitle="Supervision directe du compte et du wallet."
              >
                <div className="space-y-3">
                  <button
                    className="button-secondary w-full justify-start gap-2"
                    onClick={() => {
                      setActionError(null);
                      setDialog(isFrozen ? { type: "unfreeze" } : { type: "freeze" });
                    }}
                  >
                    {isFrozen ? <Snowflake className="size-4" /> : <Snowflake className="size-4" />}
                    {isFrozen ? "Dégeler le wallet" : "Geler le wallet"}
                  </button>
                  {isAdmin && (
                    <>
                      <button
                        className="button-secondary w-full justify-start gap-2"
                        onClick={() => {
                          setActionError(null);
                          setDialog({
                            type: "status",
                            nextStatus:
                              currentStatus === "active" ? "suspended" : "active",
                          });
                        }}
                      >
                        <ShieldAlert className="size-4" />
                        {currentStatus === "active"
                          ? "Suspendre le compte"
                          : "Réactiver le compte"}
                      </button>
                      <button
                        className="button-secondary w-full justify-start gap-2"
                        onClick={() => {
                          setActionError(null);
                          setDialog({ type: "role" });
                        }}
                      >
                        <Briefcase className="size-4" />
                        Changer le rôle
                      </button>
                      <button
                        className="button-secondary w-full justify-start gap-2"
                        onClick={() => {
                          setActionError(null);
                          setDialog({ type: "balance" });
                        }}
                      >
                        <Coins className="size-4" />
                        Ajuster le solde
                      </button>
                    </>
                  )}
                </div>
              </Panel>

              <Panel
                title="Raccourcis"
                subtitle="Navigations utiles pour le support et l’admin."
              >
                <div className="space-y-3">
                  <Link
                    to={`/transactions?user=${profile.id}`}
                    className="button-secondary w-full justify-start gap-2"
                  >
                    <Wallet className="size-4" />
                    Voir toutes les transactions
                  </Link>
                  <Link
                    to="/remittances"
                    className="button-secondary w-full justify-start gap-2"
                  >
                    <Send className="size-4" />
                    Ouvrir les transferts internationaux
                  </Link>
                  {agent && (
                    <Link
                      to="/agents"
                      className="button-secondary w-full justify-start gap-2"
                    >
                      <UserRound className="size-4" />
                      Ouvrir la liste agents
                    </Link>
                  )}
                  {merchant && (
                    <Link
                      to="/merchants"
                      className="button-secondary w-full justify-start gap-2"
                    >
                      <Store className="size-4" />
                      Ouvrir la liste marchands
                    </Link>
                  )}
                </div>
              </Panel>
            </div>
          </div>
        </>
      )}

      <ReasonDialog
        open={dialog?.type === "freeze"}
        title="Geler le wallet"
        description="Le support pourra bloquer les mouvements du wallet avec une raison tracée."
        confirmLabel="Geler"
        isPending={freezeMutation.isPending}
        onClose={() => setDialog(null)}
        onConfirm={async (reason) => freezeMutation.mutateAsync(reason)}
      />

      <ReasonDialog
        open={dialog?.type === "unfreeze"}
        title="Dégeler le wallet"
        description="Le support doit préciser pourquoi le wallet redevient opérationnel."
        confirmLabel="Dégeler"
        isPending={unfreezeMutation.isPending}
        onClose={() => setDialog(null)}
        onConfirm={async (reason) => unfreezeMutation.mutateAsync(reason)}
      />

      <ReasonDialog
        open={dialog?.type === "status"}
        title={
          dialog?.type === "status" && dialog.nextStatus === "suspended"
            ? "Suspendre le compte"
            : "Réactiver le compte"
        }
        description="Cette action modifie le statut global du profil utilisateur."
        confirmLabel={
          dialog?.type === "status" && dialog.nextStatus === "suspended"
            ? "Suspendre"
            : "Réactiver"
        }
        isPending={statusMutation.isPending}
        onClose={() => setDialog(null)}
        onConfirm={async (reason) => {
          if (dialog?.type !== "status") return;
          await statusMutation.mutateAsync({
            nextStatus: dialog.nextStatus,
            reason,
          });
        }}
      />

      <RoleDialog
        open={dialog?.type === "role"}
        currentRole={profile?.role ?? "user"}
        isPending={roleMutation.isPending}
        onClose={() => setDialog(null)}
        onConfirm={async (nextRole, reason) => {
          await roleMutation.mutateAsync({ nextRole, reason });
        }}
      />

      <BalanceDialog
        open={dialog?.type === "balance"}
        isPending={balanceMutation.isPending}
        onClose={() => setDialog(null)}
        onConfirm={async (amount, reason) => {
          await balanceMutation.mutateAsync({ amount, reason });
        }}
      />

      <RemittanceDetailModal
        item={selectedRemittance}
        onClose={() => setSelectedRemittance(null)}
      />
    </div>
  );
}

function ReasonDialog(props: {
  open: boolean;
  title: string;
  description: string;
  confirmLabel: string;
  isPending: boolean;
  onClose: () => void;
  onConfirm: (reason: string) => Promise<unknown>;
}) {
  const [reason, setReason] = useState("");

  return (
    <Modal
      open={props.open}
      title={props.title}
      description={props.description}
      onClose={() => {
        if (!props.isPending) {
          setReason("");
          props.onClose();
        }
      }}
      footer={
        <>
          <button
            className="button-secondary"
            onClick={() => {
              setReason("");
              props.onClose();
            }}
            disabled={props.isPending}
          >
            Annuler
          </button>
          <button
            className="button-primary"
            disabled={props.isPending || reason.trim().length < 3}
            onClick={async () => {
              await props.onConfirm(reason.trim());
              setReason("");
            }}
          >
            {props.confirmLabel}
          </button>
        </>
      }
    >
      <label className="block">
        <span className="mb-2 block text-sm font-medium text-slate-300">
          Motif
        </span>
        <textarea
          className="textarea"
          value={reason}
          onChange={(event) => setReason(event.target.value)}
          placeholder="Précisez le contexte opérationnel."
        />
      </label>
    </Modal>
  );
}

function RoleDialog(props: {
  open: boolean;
  currentRole: string;
  isPending: boolean;
  onClose: () => void;
  onConfirm: (nextRole: string, reason: string) => Promise<unknown>;
}) {
  const [nextRole, setNextRole] = useState(props.currentRole || "user");
  const [reason, setReason] = useState("");

  useEffect(() => {
    if (props.open) {
      setNextRole(props.currentRole || "user");
      setReason("");
    }
  }, [props.currentRole, props.open]);

  const canSubmit =
    nextRole.trim().length > 0 &&
    reason.trim().length >= 3 &&
    nextRole !== props.currentRole;

  return (
    <Modal
      open={props.open}
      title="Changer le rôle"
      description="Réservé aux administrateurs. Cette action impacte le routage et les permissions."
      onClose={() => {
        if (!props.isPending) {
          setNextRole(props.currentRole || "user");
          setReason("");
          props.onClose();
        }
      }}
      footer={
        <>
          <button
            className="button-secondary"
            onClick={() => {
              setNextRole(props.currentRole || "user");
              setReason("");
              props.onClose();
            }}
            disabled={props.isPending}
          >
            Annuler
          </button>
          <button
            className="button-primary"
            disabled={props.isPending || !canSubmit}
            onClick={async () => {
              await props.onConfirm(nextRole, reason.trim());
              setReason("");
            }}
          >
            Mettre à jour
          </button>
        </>
      }
    >
      <div className="space-y-4">
        <label className="block">
          <span className="mb-2 block text-sm font-medium text-slate-300">
            Nouveau rôle
          </span>
          <select
            className="field"
            value={nextRole}
            onChange={(event) => setNextRole(event.target.value)}
          >
            <option value="user">Client</option>
            <option value="agent">Agent</option>
            <option value="merchant">Marchand</option>
            <option value="support">Support</option>
            <option value="admin">Admin</option>
          </select>
        </label>
        <label className="block">
          <span className="mb-2 block text-sm font-medium text-slate-300">
            Motif
          </span>
          <textarea
            className="textarea"
            value={reason}
            onChange={(event) => setReason(event.target.value)}
            placeholder="Justifiez le changement de rôle."
          />
        </label>
      </div>
    </Modal>
  );
}

function BalanceDialog(props: {
  open: boolean;
  isPending: boolean;
  onClose: () => void;
  onConfirm: (amount: number, reason: string) => Promise<unknown>;
}) {
  const [amount, setAmount] = useState("");
  const [reason, setReason] = useState("");

  const parsedAmount = Number(amount.replace(",", "."));
  const canSubmit =
    Number.isFinite(parsedAmount) &&
    parsedAmount !== 0 &&
    reason.trim().length >= 3;

  return (
    <Modal
      open={props.open}
      title="Ajuster le solde"
      description="Réservé aux administrateurs pour correction exceptionnelle."
      onClose={() => {
        if (!props.isPending) {
          setAmount("");
          setReason("");
          props.onClose();
        }
      }}
      footer={
        <>
          <button
            className="button-secondary"
            onClick={() => {
              setAmount("");
              setReason("");
              props.onClose();
            }}
            disabled={props.isPending}
          >
            Annuler
          </button>
          <button
            className="button-primary"
            disabled={props.isPending || !canSubmit}
            onClick={async () => {
              await props.onConfirm(parsedAmount, reason.trim());
              setAmount("");
              setReason("");
            }}
          >
            Ajuster
          </button>
        </>
      }
    >
      <div className="space-y-4">
        <label className="block">
          <span className="mb-2 block text-sm font-medium text-slate-300">
            Montant
          </span>
          <input
            className="field"
            value={amount}
            onChange={(event) => setAmount(event.target.value)}
            placeholder="Ex: 2500 ou -2500"
          />
        </label>
        <label className="block">
          <span className="mb-2 block text-sm font-medium text-slate-300">
            Motif
          </span>
          <textarea
            className="textarea"
            value={reason}
            onChange={(event) => setReason(event.target.value)}
            placeholder="Expliquez la correction manuelle."
          />
        </label>
      </div>
    </Modal>
  );
}

function roleLabel(role?: string | null) {
  switch ((role ?? "").trim()) {
    case "agent":
      return "Agent";
    case "merchant":
      return "Marchand";
    case "support":
      return "Support";
    case "admin":
      return "Admin";
    default:
      return "Client";
  }
}

function normalizeStatus(status?: string | null) {
  return (status ?? "active").trim().toLowerCase() === "suspended"
    ? "suspended"
    : "active";
}
