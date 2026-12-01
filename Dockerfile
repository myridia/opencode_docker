FROM debian:trixie
LABEL version="0.2" maintainer="veto <veto@myridia.com>"
RUN apt-get update -y && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
  bat \
  build-essential \
  chromium \
  chromium-driver \
  curl \
  ca-certificates \
  emacs-nox \
  fd-find \
  ffmpeg \
  file \
  fonts-liberation \
  firefox-esr \
  freetds-dev \
  fzf \
  gcc \
  gdb \
  gh \
  git \
  git-lfs \
  htop \
  httpie \
  imagemagick \
  inotify-tools \
  iputils-ping \
  jq \
  lazygit \
  libffi-dev \
  libreadline-dev \
  libssl-dev \
  locales \
  mariadb-client \
  net-tools \
  netcat-openbsd \
  nodejs \
  npm \
  openjdk-21-jre-headless \
  openssh-client \
  pgcli \
  pkg-config \
  poppler-utils \
  postgresql-client \
  proxychains4 \
  python3-dev \
  python3-pip \
  python3-venv \
  pipx \
  redsocks \
  ripgrep \
  rsync \
  shellcheck \
  socat \
  sqlite3 \
  strace \
  ltrace \
  tesseract-ocr \
  tmux \
  tree \
  unzip \
  valgrind \
  vim \
  wget \
  whois \
  xz-utils \
  zlib1g-dev \
  zip \
  tar \
  dnsutils \
  traceroute \
  redis-tools \
  libxml2-dev \
  libxslt1-dev \
  libpq-dev \
  docker-cli \
  docker.io \
  sbcl \
  cl-swank \
  slime \
  elpa-paredit \
  elpa-rainbow-delimiters \
  tree-sitter-cli \
  universal-ctags \
  zstd \
  7zip \
  mercurial \
  && apt-get clean \
  && rm -rf /var/lib/apt/lists/*

RUN wget -qO /etc/apt/trusted.gpg.d/obs-openscad-nightly.asc https://files.openscad.org/OBS-Repository-Key.pub \
 && echo "deb https://ftp.gwdg.de/pub/opensuse/repositories/home:/t-paul/Debian_13/ ./" > /etc/apt/sources.list.d/openscad.list \
 && apt-get update -y \
 && apt-get install -y --no-install-recommends openscad-nightly \
 && apt-get clean \
 && rm -rf /var/lib/apt/lists/*
 
RUN ln -s /usr/bin/openscad-nightly /usr/bin/openscad

RUN curl -fsSLo /usr/local/bin/yq https://github.com/mikefarah/yq/releases/latest/download/yq_linux_amd64 \
  && chmod +x /usr/local/bin/yq \
  && curl -fsSLo /tmp/duckdb.tgz https://github.com/duckdb/duckdb/releases/latest/download/duckdb-cli-linux-amd64.tar.gz \
  && mkdir -p /tmp/duckdb \
  && tar -xzf /tmp/duckdb.tgz -C /tmp/duckdb \
  && find /tmp/duckdb -type f -name duckdb -exec cp {} /usr/local/bin/duckdb \; \
  && chmod +x /usr/local/bin/duckdb \
  && rm -rf /tmp/duckdb /tmp/duckdb.tgz

RUN curl -fsSLo /tmp/quicklisp.lisp https://beta.quicklisp.org/quicklisp.lisp \
  && sbcl --non-interactive --load /tmp/quicklisp.lisp \
      --eval '(quicklisp-quickstart:install :path "/root/quicklisp/")' \
  && printf '%s\n' '(load "/root/quicklisp/setup.lisp")' > /root/.sbclrc \
  && sbcl --non-interactive \
      --eval '(ql:quickload :alexandria)' \
      --eval '(ql:quickload :cl-ppcre)' \
      --eval '(ql:quickload :cl-json)' \
  && rm -f /tmp/quicklisp.lisp

RUN python3 -m pip install --no-cache-dir --break-system-packages  --ignore-installed urllib3 \
  requests \
  httpx \
  beautifulsoup4 \
  lxml \
  cryptography \
  selenium \
  websocket-client \
  Pillow \
  numpy \
  trimesh \
  numpy-stl \
  pymssql \
  psycopg2-binary \
  redis \
  pyyaml \
  python-dotenv \
  rich \
  ipython \
  pytest \
  ruff \
  mypy \
  pipdeptree

RUN pipx install poetry

RUN mkdir -p /opt/vnu \
 && curl -fsSL -o /opt/vnu/vnu.jar https://github.com/validator/validator/releases/latest/download/vnu.jar

# Rust toolchain (cargo, rustc, rustfmt, clippy) via rustup
RUN curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --default-toolchain stable --profile default \
 && /root/.cargo/bin/rustup component add rustfmt clippy

ENV PATH="/root/.opencode/bin:/root/.local/bin:/root/.cargo/bin:${PATH}"

COPY certs/minica.pem /usr/local/share/ca-certificates/salamander-minica.crt
RUN update-ca-certificates
ENV NODE_EXTRA_CA_CERTS=/usr/local/share/ca-certificates/salamander-minica.crt

RUN curl -fsSL https://opencode.ai/v2/install | bash
RUN mkdir -p /root/.config/opencode/agents \
 && printf '%s\n' '{"$schema":"https://opencode.ai/config.json","model":"colibri/qwen3.6-colibri","plugins":[{"package":"@khalilgharbaoui/opencode-colibri","options":{"baseURL":"http://127.0.0.1:8765/v1"}}],"providers":{"chat":{"name":"chat.salamander-jewelry.net","package":"@opencode/ai/providers/openai-compatible","settings":{"baseURL":"https://chat.salamander-jewelry.net/v1"},"models":{"qwen3.6-colibri":{"name":"Qwen3.6 Colibri (LAN)","capabilities":{"tools":true,"input":["text"],"output":["text"]},"limit":{"context":262144,"output":8192}}}}}}' > /root/.config/opencode/opencode.json \
 && printf '%s\n' '---' 'description: Short-prompt agent for the local Colibri model' 'mode: primary' 'model: colibri/qwen3.6-colibri' 'permissions:' '  - action: "*"' '    resource: "*"' '    effect: deny' '  - action: shell' '    resource: "*"' '    effect: allow' '---' 'Answer briefly. Use the shell tool when you need to look at files.' > /root/.config/opencode/agents/local.md
RUN . /root/.bashrc
COPY entrypoint.sh /usr/local/bin/
RUN chmod +x /usr/local/bin/entrypoint.sh

# Set the entrypoint to our script
ENTRYPOINT ["entrypoint.sh"]

CMD ["bash"]
