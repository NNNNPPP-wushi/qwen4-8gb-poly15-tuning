# Qwen4-35B-A3B · 8GB 显卡调优指南（RTX 5060 Laptop / sm_120 / PolyStrata poly.15）

> 给 **8GB 显存的 NVIDIA 笔记本** 的调优配方。
> 实测机器：**RTX 5060 Laptop 8GB（8151 MiB，驱动 596.36）** / Ryzen 7 7745HX（8C16T）/ 32GB RAM / Windows 11。
>
> 结果：短 prompt decode **71–88 tok/s**，新 prompt **~105–108**，HumanEval **xhigh 107–140 / high 125–130**；
> 在 DSH 里实际聊天（thinking 开）看到 **103–150 tok/s**；40k 上下文 prefill 22.8s、前缀复用 22.8ms。

---

## 这套东西是什么

用 [appergb/Qwen4-8G-Turbo](https://github.com/appergb/Qwen4-8G-Turbo)（v1.1.1-turbo，自带 OpenAI 兼容 `serve.py` + DFlash2 草稿模型）当外壳，做三件事：

1. **引擎换成上游 [PolyStrata](https://github.com/simplexai-labs/PolyStrata) v0.2.20-poly.15 的原版 `strata-poly.exe`**（这个 release 的 BUILD.json 带 sm_120）。
2. **模型换成 `Qwen4-35B-A3B-abliterated-UD-IQ4_XS`**（SC117，两片）。
3. **套上 [lilipublic/BigFatFishEngine](https://github.com/lilipublic/BigFatFishEngine) 的 26 参数配方**（原为 RTX 2060 6GB 的 native poly15 配方），并做几处适配/微调。

> BigFatFishEngine 是「配置 + 参数配方 + 实测」，不是新引擎。它的思路来自 B 站「月下雪之奶」。
> 我们把它那套参数在 5060 Laptop 8GB 上试了下来，并补了换引擎、换模型、启动方式这些步骤。

### 实测结果

| 项目 | 数值 |
|---|---:|
| 短 prompt decode | 73.3 / 71.1 / 86.0 tok/s |
| 新 prompt | 107.6 tok/s |
| HumanEval xhigh / high | 107.3 / 124.7 tok/s |
| 40k 首次 prefill | 22.8 s（≈1758 tok/s） |
| 40k decode | 74.4 tok/s |
| 40k 同 prompt 复用 | 40036 tokens → 22.8 ms |
| 40k + suffix 复用 | 39781 → 1.67 s |
| DSH 里真实对话 | 103–150 tok/s |

同机对比（越往下越新）：

| 配置 | 短 prompt | 新 prompt | xhigh |
|---|---:|---:|---:|
| Qwen4-8G-Turbo 原版 + sm120 补丁 exe（Here） | 35–44 | 45–54 | 57–60 |
| + BigFatFish 无损开关 | 32–35 | 44 | 50.8 |
| + 5 个有损开关 | 45–56 | 84 | 101.6 |
| + ctx 65536 / High 优先级 / threads 12 | 63–70 | 102 | 140 |
| poly15 原版 + BFF 参数 + 非 abliterated IQ4_XS | 74–88 | 103 | 118–128 |
| **poly15 原版 + BFF 参数 + abliterated IQ4_XS** | **71–86** | **107.6** | **107.3 / 124.7（high）** |

---

## 需要下载的东西

### 1. Qwen4-8G-Turbo 外壳

- 仓库 <https://github.com/appergb/Qwen4-8G-Turbo>
- Release <https://github.com/appergb/Qwen4-8G-Turbo/releases/tag/v1.1.1-turbo>
- 装到无空格路径，例如 `D:\Qwen4\Qwen4-8G-Turbo`。先用它自己的说明跑通 8051 服务。

### 2. PolyStrata v0.2.20-poly.15 引擎

- Release 页 <https://github.com/simplexai-labs/PolyStrata/releases/tag/v0.2.20-poly.15>
- 文件：`strata-poly-windows-x64-7a504812cb90b7e2.zip`（116 MB）
  `https://github.com/simplexai-labs/PolyStrata/releases/download/v0.2.20-poly.15/strata-poly-windows-x64-7a504812cb90b7e2.zip`
- 解压出 `strata-poly.exe`：287,815,168 字节，
  sha256 `4e651ae86fa840c099040b644fe5412b8b7fbc66bfef910cc9bf24c09cf341ba`
- BUILD.json：version `0.1.66`，cuda `13.0`，archs `[75, 80, 86, 89, 120]`（含 sm_120），src `deecbf6bd284aef4`

> ⚠️ 要 **poly.15** 这个版本，不要 poly.16 或 hip-* 版

### 3. 模型：SC117/Qwen4-35B-A3B-abliterated-UD-GGUF（UD-IQ4_XS）

<https://huggingface.co/SC117/Qwen4-35B-A3B-abliterated-UD-GGUF>（国内可用 `hf-mirror.com`）

| 文件 | 字节数 | sha256 |
|---|---:|---|
| `UD-IQ4_XS/Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00001-of-00002.gguf` | 20,516,282,464 | `7cfc30e5159a67346061c2084cf4e65f068b2b0ad17c12f255903767acdf317f` |
| `UD-IQ4_XS/Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00002-of-00002.gguf` | 11,520,258,240 | `419b93856e79a6f2338160d98d3b6b75042c57786af92c3010405b7b808dc4b4` |

> 也可以先拿 unsloth 的非 abliterated `UD-IQ4_XS` 试（同量化，速度接近）。第二片（PLE）跟其它 Qwen4 量化是同一个文件（sha `419b9385…`）。

---

## 安装步骤

### 0. 先装 Qwen4-8G-Turbo

按它 README 装好，先用它默认的 Heretic 模型把服务跑起来（`Qwen4.cmd start`），确认 `http://127.0.0.1:8051/health` 正常。

### 1. 换引擎：把 `qwen4-sm89.exe` 换成 poly15

```powershell
# 备份原 exe
Copy-Item D:\Qwen4\Qwen4-8G-Turbo\lowbit\poly\qwen4-sm89.exe D:\Qwen4\Qwen4-8G-Turbo\lowbit\poly\qwen4-sm89.exe.orig-sm89.bak
# 把 PolyStrata 解压出来的 strata-poly.exe 复制过去
Copy-Item .\strata-poly.exe D:\Qwen4\Qwen4-8G-Turbo\lowbit\poly\qwen4-sm89.exe -Force
```

然后改 `D:\Qwen4\Qwen4-8G-Turbo\native\build-info.json` 的 `installed_sha256` 为
`4e651ae86fa840c099040b644fe5412b8b7fbc66bfef910cc9bf24c09cf341ba`（否则 `verify_package()` 会 hash 不过）。

### 2. 放模型 + 改路径

把两片 gguf 放进 `D:\Qwen4\Qwen4-8G-Turbo\lowbit\IQ4_XS_abl\`（保留原文件名）。

改 `qwen_local\lowbit_engine.py`：

**(a) `model_path()` 开头加一段**（优先用 abliterated 的 IQ4_XS）：

```python
def model_path(key):
    if key in ("q4", "q4-ple"):
        name = ("Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00001-of-00002.gguf" if key == "q4"
                else "Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00002-of-00002.gguf")
        p = BASE / "IQ4_XS_abl" / name
        if p.is_file():
            return p
    ...
```

**(b) `production_files()` 里 q4 的期望 sha** 改成 `7cfc30e5…`（q4-ple 同 `419b9385…`，不用动）：

```python
    for key in ("q4", "q4-ple"):
        if key == "q4":
            yield model_path(key), "7cfc30e5159a67346061c2084cf4e65f068b2b0ad17c12f255903767acdf317f"
        else:
            yield model_path(key), FILES[key.replace("q4", WEIGHT_SOURCE)][2]
```

### 3. 让 poly15 认识这些参数（适配 qwen4 补丁版的差异）

poly15 原版不认 qwen4 补丁版的几个参数：

- 删掉 `poly_command()` 里的 `"--radix-prefix", "--radix-fork-min", "64"` 三项（poly15 没有这俩选项）
- `"--checkpoint-dtype", "q8_0"` → `"bf16"`（poly15 只认 f32/bf16；不然报 `expected f32 or bf16`）

再加一个 extra 参数入口（`poly_command()` 的 `return cmd` 前）：

```python
    extra = BASE.parent / "runtime" / "extra_args.txt"
    if extra.is_file():
        cmd += extra.read_text(encoding="utf-8").split()
```

### 4. 写参数：`runtime\extra_args.txt`

整份文件就一行（内容见 [configs/extra_args.txt](configs/extra_args.txt)）：

```text
--window 8 --lookup 3 --prompt-cache 4 --draft-cache-boost 2.0 --defer-rank -1 --snap-dtype fp16 --tail-skip 4 --cache-bias 0.5 --prefill-cache-bias 0.5 --dense-requant q4_k --vram-reserve-mib 128 --threads 12 --prompt-int8 --expert-swaps 256
```

这些参数来自 BigFatFishEngine 的 native-8083 配方，针对性调整：

- `--prompt-int8`、`--expert-swaps 256`：在 qwen4 补丁版引擎上会卡死（25s 无 native progress → 503），**在 poly15 原版上正常**。
- `--vram-reserve-mib 128`（Qwen4 默认 208）
- `--threads 12`（BFF 用 12，Qwen4 默认 24；本机 8C16T）
- 其余（window/lookup/prompt-cache/draft-cache-boost/defer-rank/snap-dtype/tail-skip/cache-bias/prefill-cache-bias/dense-requant）是 BFF 的「有损加速开关」，速度主要靠它们。

### 5. 可选：threads / pin 的小改

- `qwen_local/session.py`、`serve.py` 里 threads 默认 24 → 8（或保持 12 由 engine 参数传）
- `qwen_local/lowbit_engine.py` 里 `pin_gib = 8.0  # tuned for 128K context on this 32GB host`（原为公式算 2.8）
- `runtime/extra_args.txt` 里 `--threads 12` 最后生效（原 cmd 里的 `--threads 8` 被覆盖，后写的赢）

### 6. 启动

```powershell
cd D:\Qwen4\Qwen4-8G-Turbo
.\Qwen4.cmd start --context 131072
```

**别用普通子进程启动**：如果是从 DSH 的工具里起的，DSH 一重启会把 8051 一起带走。用 WMI 起，脱离进程树：

```powershell
Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{
  CommandLine = 'cmd.exe /c "cd /d D:\Qwen4\Qwen4-8G-Turbo && Qwen4.cmd start --context 131072 > runtime\start_wmi.log 2>&1"'
}
```

起来后给服务进程设 High 优先级（`Get-Process -Id <pid> | % { $_.PriorityClass = 'High' }`，pid 在 `http://127.0.0.1:8051/health` 的 `pid` / `worker_pid`）。
脚本见 [scripts/start-8051-wmi.ps1](scripts/start-8051-wmi.ps1)。

### 7. （可选）在 DSH 里当一个 provider 用

`~/.dsh/profiles/desktop/cordis.patch.yml` 的 `llm-pi-ai.providers` 里加一个：

```yaml
      qwen4-turbo:
        displayName: Qwen4-8G-Turbo (poly15)
        api: openai-completions
        baseURL: http://127.0.0.1:8051/v1
        apiKeyEnv: STRATA_LOCAL_KEY   # 8051 不校验 key，填个已存在的凭据名即可
        reasoning: high
        streamIdleTimeoutMs: 3600000
        compat:
          supportsStore: false
          thinkingFormat: openai
        models:
          - id: Qwen4-35B-A3B
            name: Qwen4 35B A3B (poly15 tuned)
            contextWindow: 131072
            maxTokens: 32768
            input: [ text ]
            reasoningEfforts:
              off:
              low: low
              medium: high
              high: high
              max: xhigh
```

**注意**：DSH 的 compaction 会预留 65536 的 headroom；
`contextWindow` 必须满足 `contextWindow − maxTokens − 65536 > 0`。
一开始设成 65536 会报 `MODEL_SWITCH_COMPACTION_FAILED`，改成 **131072** 就好了（同时引擎也要 `--context 131072`）。

完整片段见 [configs/dsh-qwen4-turbo-provider.yml](configs/dsh-qwen4-turbo-provider.yml)。

---

## 踩过的坑

- **`--prompt-int8` / `--expert-swaps 256`**：qwen4 补丁版引擎（PR#1 sm120）上会卡死；poly15 原版 OK。
- **`--radix-prefix` / `--radix-fork-min`**：poly15 原版不认，要删。
- **`--checkpoint-dtype q8_0`**：poly15 只认 f32/bf16 → `bf16`。
- **`verify_package` 报 Unexpected SHA-256**：换引擎/换模型后必须更新 `native/build-info.json` 的 `installed_sha256` 和 `production_files()` 里 q4 的 sha。
- **模型路径**：`poly_session` 会把 `--model` 转成相对 `D:\Qwen4\Qwen4-8G-Turbo` 的路径 → 模型必须在包目录下（不能在 C:\Users\…\Downloads）。
- **DSH 重启带走 8051**：用 WMI `Win32_Process.Create` 起，或注册个计划任务。
- **DSH 的 contextWindow 填 65536 会 model switch fail**（见上）。
- **显存要空**：如果别的程序占了几 GB 显存，进 VRAM 的专家会从 ~2400 掉到 ~1450，速度会降。
- 5 个有损开关（snap-dtype fp16 / tail-skip 4 / cache-bias 0.5 / prefill-cache-bias 0.5 / dense-requant q4_k）是近似；BFF 在 20 题上没测出可见质量差（89 题 74.2%），但确实有损。在意质量可以去掉它们，速度大约腰斩。

## 其它试过但不行的

- **BigFatFishEngine 的 `contrib/qwen4-sm120/qwen4-sm120-win64.zip`**（给 Qwen4-8G-Turbo 的 sm120 重编译）：能跑但更慢（36–39 vs 39–44），而且把 dense-requant 降到 q4_k 才肯启动。不如 poly15 原版。
- **BigFatFish 的「无损 5 项」单独加**：没收益（32–35）。
- **Qwen4-8G-Turbo 的 sm120 PR#1 exe**（`xxsxjt/Qwen4-8G-Turbo` 的 `feat/rtx50-sm120` 分支）：能用，到 63–70 tok/s（加 BFF 后）；被 poly15 原版 + IQ4_XS 取代。
- **非 abliterated UD-IQ4_XS**：和 abliterated 速度接近（74–88）。
- **IQ4_XS 配 qwen4 补丁版引擎**：不稳定，会挂（25s 无 native progress）。

## 复现与免责

- 所有数字都是这一台机器（RTX 5060 Laptop 8GB / Ryzen 7 7745HX / 32GB / Win11）现场测得，`--context 131072`。
- 8GB 其它 sm_120 卡应该同量级，但没有测过别的型号。
- abliterated 模型是社区微调版，请自行判断使用限制（许可证见模型仓库）。
- 引擎：PolyStrata（MIT）；外壳：Qwen4-8G-Turbo；参数来源：BigFatFishEngine。

## 附：实测时还装了 DSH 显示插件

- [PriRex Monitor](https://github.com/Prirex/dsh-PriRex-Monitoring-DeepSeek-Harness)：侧栏 Monitor，显示 GPU/VRAM/温度/功耗/CPU/tok 速度。
  它的 tok/s 只统计已提交的 assistant/message（生成中一直是 0）。
  我们给它加了个本地补丁：订阅 `agent/assistant-stream`，按字符数估 token（约 2.9 字符/token，从会话日志校准），就有了实时 tok/s。
  （不改也能用；这个补丁只影响显示。）
