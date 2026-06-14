import { useState } from "react";
import { Navigate } from "react-router-dom";
import { ShieldCheck } from "lucide-react";
import { useAuth } from "./auth-context";
import { parseError } from "../../lib/utils";

export function LoginPage() {
  const { isBackoffice, loading, signIn } = useAuth();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [isSubmitting, setIsSubmitting] = useState(false);

  if (!loading && isBackoffice) {
    return <Navigate to="/dashboard" replace />;
  }

  async function handleSubmit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError(null);
    setIsSubmitting(true);

    try {
      await signIn(email.trim(), password);
    } catch (err) {
      setError(parseError(err));
    } finally {
      setIsSubmitting(false);
    }
  }

  return (
    <div className="flex min-h-screen items-center justify-center px-6 py-10">
      <div className="grid w-full max-w-5xl gap-6 lg:grid-cols-[1.05fr_0.95fr]">
        <section className="panel relative overflow-hidden p-8 lg:p-10">
          <div className="absolute inset-0 bg-[radial-gradient(circle_at_top_right,rgba(69,208,194,0.16),transparent_30%)]" />
          <div className="relative">
            <div className="inline-flex items-center gap-3 rounded-full border border-stroke bg-panelSoft px-4 py-2 text-sm text-slate-300">
              <ShieldCheck className="size-4 text-accent" />
              Backoffice SendMoney
            </div>
            <h1 className="mt-6 max-w-xl text-4xl font-bold leading-tight text-white">
              Un vrai poste de pilotage web pour le support et l’administration.
            </h1>
            <p className="mt-4 max-w-lg text-base leading-7 text-slate-400">
              Cette interface React reprend les mêmes règles métier Supabase que le
              mobile. Ici, on supervise, on valide et on traite les incidents sans
              dupliquer la logique serveur.
            </p>
            <div className="mt-10 grid gap-4 sm:grid-cols-2">
              <div className="panel-soft p-4">
                <p className="text-sm text-slate-400">Périmètre</p>
                <p className="mt-2 font-semibold text-white">
                  Users, agents, marchands, KYC, incidents
                </p>
              </div>
              <div className="panel-soft p-4">
                <p className="text-sm text-slate-400">Source de vérité</p>
                <p className="mt-2 font-semibold text-white">
                  RPC Supabase + RLS existantes
                </p>
              </div>
            </div>
          </div>
        </section>

        <section className="panel p-8 lg:p-10">
          <h2 className="text-2xl font-semibold text-white">Connexion</h2>
          <p className="mt-2 text-sm text-slate-400">
            Réservé aux comptes <code>admin</code> et <code>support</code>.
          </p>

          <form className="mt-8 space-y-4" onSubmit={handleSubmit}>
            <div>
              <label className="mb-2 block text-sm font-medium text-slate-300">
                Email
              </label>
              <input
                className="field"
                type="email"
                placeholder="admin@sendmoney.app"
                value={email}
                onChange={(event) => setEmail(event.target.value)}
                required
              />
            </div>

            <div>
              <label className="mb-2 block text-sm font-medium text-slate-300">
                Mot de passe
              </label>
              <input
                className="field"
                type="password"
                placeholder="••••••••"
                value={password}
                onChange={(event) => setPassword(event.target.value)}
                required
              />
            </div>

            {error && (
              <div className="rounded-2xl border border-rose-500/30 bg-rose-500/5 px-4 py-3 text-sm text-rose-300">
                {error}
              </div>
            )}

            <button className="button-primary w-full" disabled={isSubmitting}>
              {isSubmitting ? "Connexion..." : "Ouvrir le backoffice"}
            </button>
          </form>
        </section>
      </div>
    </div>
  );
}
