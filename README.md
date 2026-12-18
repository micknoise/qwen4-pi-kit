# qwen4-pi-kit

A local coding assistant for an Apple Silicon MacBook: the **Qwen4-35B-A3B** model, served on your own Mac by **[oMLX](https://github.com/jundot/omlx)**, used through the **[pi](https://github.com/earendil-works/pi)** coding agent in Terminal. Nothing is sent to the cloud.

The settings are tuned and tested on a **14-inch MacBook Pro, M3 Pro, 36 GB memory**. One script installs everything into your home folder. You don't need an administrator account unless you choose the larger context.

## What you need

- An Apple Silicon Mac with **36 GB of memory** (32 GB may work, but it's untested and tight)
- **macOS 15 (Sequoia) or later**
- **60 GB of free disk**: 34 GB for the model plus up to 20 GB for oMLX's cache
- A good connection for the first install (about 35 GB to download)

## Install

Open **Terminal** and run:

```bash
git clone https://github.com/micknoise/qwen4-pi-kit.git
cd qwen4-pi-kit
./install.sh
```

If you don't have `git`, download the ZIP from the green **Code** button on GitHub, unzip it, then in Terminal type `cd ` (with a space), drag the folder into the window, press Return and run `./install.sh`.

The script:

1. checks your Mac
2. installs oMLX 0.8.5 in `~/Applications` (the download is checked against its published checksum)
3. downloads the model, about 34 GB. If the download stops, run `./install.sh` again and it carries on where it left off
4. sets up oMLX for this Mac
5. installs Node.js (if needed) and pi in `~/.local`
6. sets up pi to use the model
7. starts the server and runs `./check.sh`

**Options**

| Option | What it does |
|---|---|
| `--extended` | 80K context instead of 64K. Raises the Mac's GPU memory limit to 30 GB, which needs an **administrator password** |
| `--login` | Start the model server whenever you log in. By default it only runs when you start it |
| `--port N` | Use a port other than 8000 |

You can run `./install.sh` again at any time, for example to add `--extended` later. Give all the options you want each time: running it without `--login` turns starting at login off again. Finished steps are skipped, and any config file it changes is backed up first as `*.bak-qwen4kit-DATE`.

## Use it

1. Start the server: open **Start oMLX** in the Applications folder inside your home folder. Skip this if you used `--login`.
2. Open a **new** Terminal window, go to a project folder and run `pi`:

   ```bash
   cd ~/my-project
   pi
   ```

3. Type what you want done. `/model` switches models, `/hotkeys` lists shortcuts, and `/quit` (or Ctrl+C twice) quits. `pi --continue` picks up the last session in that folder.

When you're done, open **Stop oMLX** to free about 24 GB of memory.

If something seems wrong, run `./check.sh`.

## Why it's set up this way

The model is large for a 36 GB Mac, so most of the settings are about memory:

| Setting | Value | Why |
|---|---|---|
| Model build | `oQ4e-fp16-mtp`, 4-bit | Fits in memory with room for long prompts. MTP makes decoding faster |
| Server | oMLX, not Ollama | Ollama won't load this model on 32–36 GB Macs |
| SSD N-gram Offload | on | Keeps the model's 12 GB n-gram table on disk instead of in memory |
| Prefill chunks | 1,024 tokens (oMLX's default is 2,048) | Lower memory peaks while reading long prompts, with no noticeable loss of speed. oMLX has no setting for this, so `~/.omlx/launcher/serve.sh` patches it at startup. That's why the kit pins oMLX 0.8.5 |
| Context | 64K, or 80K with `--extended` | 80K was stable in testing and 96K was not. 64K fits within macOS's default GPU memory limit |
| Requests at once | 1 | Two long prompts at once don't fit |
| Memory guard | aggressive | oMLX stops a request instead of letting the Mac swap heavily |
| pi max output | 16,384 tokens | Includes thinking. Stops runaway thinking |
| pi thinking level | low | Higher levels think for minutes and use up the context |
| pi summarises at | context minus 16K | Leaves room for the next reply |

pi also gets two additions:

- **`~/.pi/agent/AGENTS.md`**: rules that suit a model with a smaller context. Keep files small, keep a `MAP.md` of the project, and keep a `PLAN.md` checklist for multi-step tasks so work survives summarising.
- **`~/.pi/agent/extensions/auto-continue.ts`**: if a reply is cut off because the context is full, it summarises and tells the model to carry on, up to 3 times.

## What to expect

Measured on a 36 GB M3 Pro with Chrome open:

| Prompt size | Wait for first token | Speed | oMLX peak memory |
|---|---|---|---|
| ~1K | 2 s | 48 tok/s | 23 GB |
| 32K | ~55 s | 42–46 tok/s | 26 GB |
| 64K | ~110 s | 38 tok/s | 26 GB |
| 80K (`--extended`) | ~140 s | 36 tok/s | 28 GB |

Tool calls (reading and editing files, running commands) kept working up to 100K tokens in testing.

**Known limits**

- **Close memory-heavy apps** such as Slack, or large numbers of browser tabs, before long sessions.
- Long prompts take minutes before the first word appears, as the table shows. That's normal.
- The 8-bit KV cache is turned on but has no effect yet in oMLX 0.8.5, because of [an oMLX bug](https://github.com/jundot/omlx/issues/5986).
- The oMLX log warns that the Metal cap is below oMLX's static ceiling. That's expected: the memory guard stops requests before the cap is reached.
- The model build uses fp16, chosen for M1/M2 chips. Its makers suggest a bf16 build for M3 and later, such as `mlx-community/Qwen4-35B-A3B-oQ4e-mtp`, which may be slightly faster. The fp16 build is the one tested here.

## What it changes on your Mac

| Where | What |
|---|---|
| `~/Applications/oMLX.app`, `Start oMLX.app`, `Stop oMLX.app` | the server and its shortcuts |
| `~/.omlx/` | the model, oMLX settings, the launcher, logs and cache |
| `~/Library/LaunchAgents/local.omlx-server.plist` | how the server is started; it runs at login only with `--login` |
| `~/.local/` | Node.js (if you didn't have 22.19 or later) and pi |
| `~/.zprofile`, `~/.bash_profile` | one line adding `~/.local/bin` to your PATH |
| `~/.pi/agent/` | `models.json`, `settings.json`, `AGENTS.md` and the extension. Other models you had in pi are kept |
| `/Library/LaunchDaemons/local.iogpu-wired-limit.plist` | `--extended` only: sets the GPU memory limit at startup |

## Remove it

Open **Stop oMLX** first, then:

```bash
launchctl bootout gui/$(id -u)/local.omlx-server 2>/dev/null
rm -rf ~/.omlx ~/Applications/oMLX.app ~/Applications/"Start oMLX.app" ~/Applications/"Stop oMLX.app" \
       ~/Library/LaunchAgents/local.omlx-server.plist
npm uninstall -g --prefix ~/.local @earendil-works/pi-coding-agent   # and rm -rf ~/.pi to remove pi's settings and sessions
sudo rm -f /Library/LaunchDaemons/local.iogpu-wired-limit.plist      # only if you used --extended; restart afterwards
```

## Credits

- [oMLX](https://github.com/jundot/omlx) by jundot
- [Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B) by Qwen. The 4-bit build is [evsinlb/Qwen4-35B-A3B-oQ4e-fp16-mtp](https://huggingface.co/evsinlb/Qwen4-35B-A3B-oQ4e-fp16-mtp), pinned to the tested revision
- [pi](https://github.com/earendil-works/pi) by Earendil Works

## Licence

The kit's own files are under the [MIT licence](LICENSE). oMLX, the model and pi are downloaded from their makers and keep their own licences.
