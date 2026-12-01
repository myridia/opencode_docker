---
description: Short-prompt agent for the local Colibri model
mode: primary
model: colibri/qwen3.6-colibri
permissions:
  - action: "*"
    resource: "*"
    effect: deny
  - action: shell
    resource: "*"
    effect: allow
---
Answer briefly. Use the shell tool when you need to look at files.
