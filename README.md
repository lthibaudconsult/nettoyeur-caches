# Nettoyeur de caches

Alternative gratuite et minimale aux nettoyeurs Windows du commerce : un seul script PowerShell avec une fenêtre, sans installation ni publicité.

## Ce qu'il nettoie

| Élément | Coché par défaut |
|---|---|
| Fichiers temporaires Windows (`%TEMP%`) | oui |
| Corbeille | oui |
| Caches Brave, Opera, Chrome, Edge (cache, code, GPU) | oui |
| Cache Discord | oui |
| Rapports d'erreurs et dumps | oui |
| Cache des miniatures | non |
| Cache de shaders DirectX / NVIDIA | non (les jeux saccadent un moment le temps de les recompiler) |
| `C:\Windows\Temp` *(administrateur)* | oui |
| Téléchargements de Windows Update *(administrateur)* | non |

## Utilisation

1. Double-cliquer sur **`Nettoyeur.cmd`**.
2. **Analyser** : affiche la place occupée par chaque élément, sans rien toucher.
3. Cocher, puis **Nettoyer** : confirmation, avertissement si un navigateur ou Discord est ouvert, puis bilan de la place libérée.
4. **Relancer en administrateur** débloque les deux éléments système. **Programmes au démarrage** ouvre la page correspondante des Paramètres Windows.

## Sécurités

- Ne touche qu'à des caches et fichiers temporaires, jamais aux documents.
- Les fichiers en cours d'utilisation sont ignorés.
- Les liens et jonctions ne sont jamais suivis : impossible de déborder vers un autre dossier.
- Pas de « nettoyage du registre » : sous Windows 10 et 11, il n'apporte rien et c'est la principale source de casse de ce genre d'outil.

## Prérequis

Windows 10 ou 11 avec Windows PowerShell 5.1 (présent d'origine).

## Licence

MIT — voir [LICENSE](LICENSE).
