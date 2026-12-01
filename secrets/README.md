# Secrets Management

## 首发不带 secrets

本仓库默认**不包含任何 secrets**。所有模块在无 secrets 时都能正常求值和构建。
`secrets/` 目录仅作为接入加密方案的占位，`.gitignore` 排除：

- `secrets/*.age` — agenix 加密文件
- `secrets/*.key` — 本地私钥（绝对不能入库）

## 方案一: agenix

agenix 基于 age 加密，每个 secret 文件一个 `.age`。

### 1. 作为 flake input 加入

```nix
# flake.nix
agenix = {
  url = "github:ryant4/agenix";
  inputs.nixpkgs.follows = "nixpkgs";
};
```

### 2. 启用 NixOS 模块

```nix
# hosts/<host>/configuration.nix
agenix.age.identities = [ "/home/<user>/.ssh/id_ed25519" ];
```

### 3. 加密 / 解密

```bash
# 加密
agenix -e secrets/my-secret.age -r ssh-ed25519 AAAA... < plaintext.txt

# 解密（本地测试）
agenix -d secrets/my-secret.age > plaintext.txt
```

### 4. 消费

在模块里 `config.age.secrets.my-secret.path`。

---

## 方案二: sops-nix

sops-nix 基于 age 或 PGP，统一管理一个 `.sops.yaml` 密钥配置。

### 1. 作为 flake input 加入

```nix
# flake.nix
sops-nix = {
  url = "github:Mic92/sops-nix";
  inputs.nixpkgs.follows = "nixpkgs";
};
```

### 2. 启用 NixOS 模块

```nix
# hosts/<host>/configuration.nix
sops.defaultSopsFile = ./secrets/secrets.yaml;
sops.age.keyFile = "/home/<user>/.ssh/id_ed25519";
```

### 3. 编辑

```bash
# 首次生成
sops -age <public-key> secrets/secrets.yaml

# 加密的 YAML 里写:
# my-secret: your-value-here
```

### 4. 消费

在模块里 `config.sops.secrets.my-secret.path`。

---

## 推荐

- **个人单机**: agenix（简单，文件级加密）
- **多机器共享**: sops-nix（统一配置、便于审计）

两者都用 age，所以私钥管理是一样的——`~/.ssh/id_ed25519` 或专用 age key。

---

## 当前状态

仓库里没有任何 `secrets/*.age` 或 `secrets/*.yaml`。如果接入任一方案，需要：

1. 在 `flake.nix` 加入对应 flake input（如上）
2. 在每台主机的 `configuration.nix` 启用对应模块
3. 加密实际 secret 文件并入库（文件本身加密后可安全提交）
