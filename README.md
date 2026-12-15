# Threads of Mana

> Projeto de jogo desenvolvido com Godot 4.7, acompanhado de launcher com atualização automática, página web e estrutura de servidor.

![Prévia do Threads of Mana](./assets/preview.webp)

## Sobre o projeto

Threads of Mana é um projeto de jogo desenvolvido com Godot 4.7. Sua estrutura reúne os componentes necessários para o desenvolvimento, execução e distribuição do jogo, incluindo um launcher com atualização automática e scripts para gerenciamento do servidor.

O projeto também conta com ferramentas para executar múltiplas instâncias localmente e realizar testes de carga com bots.

## Estrutura do projeto

```text
threads-of-mana/
├── game/       # Jogo desenvolvido no Godot 4.7
├── launcher/   # Launcher com atualização automática
├── site/       # Página do projeto
├── server/     # Scripts de gerenciamento da VM
└── assets/     # Imagens utilizadas no README
```

## Tecnologias e ferramentas

- Godot 4.7
- GDScript
- Servidor headless
- Launcher com atualização automática

## Desenvolvimento local

Para testar o jogo com múltiplas instâncias:

1. Abra o projeto no editor Godot.
2. Acesse **Debug > Customize Run Instances**.
3. Configure de 2 a 3 instâncias.
4. Utilize os seguintes argumentos:

**Instância 1 — Servidor**

```bash
--server
```

**Demais instâncias — Clientes**

```bash
--name=Fulano --address=127.0.0.1
```

Os argumentos dos clientes permitem entrar diretamente na conexão local, pulando o menu.

## Servidor headless

Para iniciar o servidor sem interface gráfica:

```bash
godot --headless --path game -- --server --port=7777
```

## Bots de teste

Para executar bots de carga e teste:

```bash
godot --headless --path game -- --bot --quit-after=30
```

Também é possível simular perda de pacotes:

```bash
godot --headless --path game -- --bot --quit-after=30 --loss=0.15
```

## Publicação de versões

O processo de publicação utiliza tags Git. Para criar e enviar uma nova versão:

```bash
git tag v0.1.0
git push origin v0.1.0
```

## Desenvolvedor

**João Batista Júnior**

- [GitHub](https://github.com/JoaoBatistaJr)
- [Portfólio](https://juniorsantos.dev.br/)
