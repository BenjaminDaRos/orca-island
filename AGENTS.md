# Conventions
Swift natif, macOS 15+, SwiftPM, aucune dépendance sans nécessité.
Séparer modèle métier et UI. Tester toute classification et résolution d'identité.
Ne jamais affirmer un état ou une navigation sans preuve Orca. Ne jamais approuver automatiquement.
Ne pas modifier Orca, ses hooks ou ses réglages sans accord explicite.
Ne pas conserver de transcript ni fixture contenant des données personnelles.
Lors de l’ouverture de toute nouvelle pull request, inclure dans sa description des captures d’écran illustrant les nouvelles fonctionnalités et les modifications visibles de l’interface, sans données personnelles. Si aucune modification visuelle n’est concernée, le préciser dans la description.
Exécuter swift run OrcaCoreTests et scripts/build.sh après les changements.
