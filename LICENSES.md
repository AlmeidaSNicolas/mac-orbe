# Licenças

O Mac Orbe (o aplicativo) não inclui código de terceiros. O único recurso de terceiros é a logo do Claude descrita abaixo. Usa apenas frameworks da Apple presentes no macOS (SwiftUI, AppKit, EventKit, AVFoundation, Network, IOKit, CoreAudio, QuickLook, ServiceManagement, Carbon HIToolbox) e ícones SF Symbols, que só podem ser usados em aplicativos para plataformas Apple.

O ícone do aplicativo é original, gerado por `Scripts/gerar-icone.swift`.

O NotchNook (lo.cafe) serviu apenas como referência de experiência, a partir da página pública do produto. Nenhum código, recurso gráfico ou mecanismo de licenciamento dele foi extraído ou usado.

Os ícones de Claude, ChatGPT, WhatsApp, Discord, Spotify e dos demais aplicativos não fazem parte do repositório: o Mac Orbe lê, em tempo de execução, o ícone do aplicativo instalado no Mac. As marcas pertencem aos seus donos.

A exceção é a logo do Claude mostrada no uso dos agentes (`Notch/Resources/logo-claude.svg`), que vem do pacote [Lobe Icons](https://github.com/lobehub/lobe-icons) (licença MIT, Copyright (c) 2023 LobeHub). A licença cobre o arquivo; a marca Claude pertence à Anthropic, e o Mac Orbe não é afiliado a ela.

## Pasta `Video`

O vídeo de lançamento não faz parte do aplicativo. Ele usa a fonte Inter (SIL Open Font License, em `Video/fonts/OFL-Inter.txt`) e, na hora de renderizar, os pacotes npm three.js (MIT) e puppeteer-core (Apache 2.0), que não estão no repositório. A trilha é um arranjo próprio, sintetizado por `Video/musica/compor.py`, de "Na Gruta do Rei da Montanha" (Edvard Grieg, 1875, domínio público).
