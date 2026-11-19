-- Migration 32 : Gestion des utilisateurs/collaborateurs, affectation aux magasins,
-- option premier mot de passe, et quotas d'utilisateurs par palier d'abonnement.

-- 1. Ajout des colonnes sur public.utilisateurs
alter table public.utilisateurs
  add column if not exists identifiant varchar(100),
  add column if not exists nom_complet varchar(200),
  add column if not exists doit_changer_mot_de_passe boolean not null default false,
  add column if not exists actif boolean not null default true;

-- 2. Index d'unicité et de recherche
create unique index if not exists idx_utilisateurs_identifiant_unique
  on public.utilisateurs (lower(identifiant))
  where identifiant is not null;

create index if not exists idx_utilisateurs_telephone_search
  on public.utilisateurs (telephone)
  where telephone is not null;

-- 3. Assouplissement du check de rôle pour supporter les différents rôles
alter table public.utilisateurs drop constraint if exists utilisateurs_role_check;
alter table public.utilisateurs add constraint utilisateurs_role_check
  check (role in ('admin_entreprise', 'gerant', 'tresorier', 'caissier', 'magasinier', 'collaborateur'));

-- 4. Cohérence magasin : admin_entreprise n'a pas de magasin spécifique,
-- les autres rôles peuvent être affectés à un magasin.
alter table public.utilisateurs drop constraint if exists role_magasin_coherence;
alter table public.utilisateurs add constraint role_magasin_coherence check (
  (role = 'admin_entreprise' and magasin_id is null) or
  (role <> 'admin_entreprise')
);

-- 5. RLS utilisateurs : Permettre aux administrateurs d'entreprise de voir tous les collaborateurs de leur entreprise
drop policy if exists "admin_select_utilisateurs_entreprise" on public.utilisateurs;
create policy "admin_select_utilisateurs_entreprise"
on public.utilisateurs for select
using (
  entreprise_id = public.current_entreprise_id()
);

-- 6. RLS magasins : Permettre aux administrateurs d'entreprise de créer et modifier leurs magasins
drop policy if exists "admin_insert_magasins" on public.magasins;
create policy "admin_insert_magasins"
on public.magasins for insert
with check (
  entreprise_id = public.current_entreprise_id() and
  public.current_role() = 'admin_entreprise'
);

drop policy if exists "admin_update_magasins" on public.magasins;
create policy "admin_update_magasins"
on public.magasins for update
using (
  entreprise_id = public.current_entreprise_id() and
  public.current_role() = 'admin_entreprise'
);

-- 7. Quotas d'utilisateurs autorisés par palier
alter table public.paliers_abonnement
  add column if not exists utilisateurs_max integer;

update public.paliers_abonnement set utilisateurs_max = 2 where code = 'standard';
update public.paliers_abonnement set utilisateurs_max = 5 where code = 'medium';
update public.paliers_abonnement set utilisateurs_max = 10 where code = 'premium';
update public.paliers_abonnement set utilisateurs_max = null, magasins_max = 5 where code = 'premium_plus';

