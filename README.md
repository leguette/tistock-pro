# TiStock Pro — première base professionnelle

Application web multi-boutiques (SaaS) : chaque commerçant crée son compte, gère son inventaire et reçoit des commandes dans son propre espace.

## Prérequis
- Node.js 20+
- Un projet Supabase
- Un terminal

## Installation
1. Créez un projet sur https://supabase.com.
2. Dans Supabase > SQL Editor, exécutez `supabase/schema.sql`.
3. Dans Authentication > URL Configuration, configurez les URL locales et de production.
4. Copiez `.env.example` vers `.env` et renseignez `VITE_SUPABASE_URL` et `VITE_SUPABASE_ANON_KEY`.
5. Dans un terminal, à la racine du projet :
   ```bash
   npm install
   npm run dev
   ```
6. Ouvrez l'adresse locale indiquée par Vite.

## Fonctionnalités incluses
- Inscription et connexion par e-mail/mot de passe.
- Création automatique d'une boutique indépendante à l'inscription.
- Gestion des produits et des stocks.
- Tableau de bord, alertes de stock et suivi des commandes.
- Catalogue public par URL `/boutique/slug`.
- Formulaire de commande public avec calcul du prix côté serveur.
- Transition de commande et déduction du stock par fonction SQL transactionnelle.
- Politiques Row Level Security (RLS) pour isoler les boutiques.

## À finaliser avant une commercialisation
Cette base est un premier socle technique, pas encore un service SaaS prêt à facturer.
- Déployer l'application (ex. Vercel/Netlify) et configurer un domaine.
- Ajouter l'envoi et la vérification e-mail, récupération de mot de passe et protections anti-abus.
- Mettre les photos dans Supabase Storage avec des règles d'accès et une limite de taille.
- Ajouter une passerelle de paiement réellement disponible dans les pays ciblés et un contrôle serveur des abonnements.
- Ajouter conditions d'utilisation, confidentialité, sauvegardes, journalisation et tests de sécurité.
- Ajouter une fonction serveur/Edge Function pour limiter les commandes publiques, prévenir le spam et gérer les notifications WhatsApp.
- Pour les commandes publiques, envisager un captcha et des limites de fréquence.

## Important
- Ne mettez jamais la clé `service_role` dans le code du navigateur.
- Les clients créent des commandes en attente ; seul le commerçant connecté peut changer leur statut.
- Le catalogue public affiche les produits disponibles. Les informations privées des clients ne sont pas exposées au catalogue.
