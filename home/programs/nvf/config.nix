# nvf module holding the actual Neovim configuration.
# Shared by the home-manager module (./default.nix) and the flake output
# `packages.x86_64-linux.nvim` (run with `nix run .#nvim`).
{
  lib,
  pkgs,
  ...
}:
let
  inherit (lib.generators) mkLuaInline;

  # Not packaged in nixpkgs; pinned to the commit from the old lazy-lock.json.
  sunset-nvim = pkgs.vimUtils.buildVimPlugin {
    pname = "sunset.nvim";
    version = "0-unstable-3da65f6";
    src = pkgs.fetchFromGitHub {
      owner = "JManch";
      repo = "sunset.nvim";
      rev = "3da65f6717f64600f4eab9cdb73506d681ed0d45";
      hash = "sha256-cXfV4NGckLyoJfcGEf4QNmZeVdAHB9g2CdAZVBmqAXE=";
    };
  };

  mkMap = mode: key: action: desc: {
    inherit
      mode
      key
      action
      desc
      ;
  };
  luaMap = mode: key: action: desc: {
    inherit mode key desc;
    action = action;
    lua = true;
  };
in
{
  vim = {
    viAlias = false;
    vimAlias = false;

    # Only use the keymaps defined below, not nvf's built-in defaults.
    vendoredKeymaps.enable = false;

    extraPackages = with pkgs; [
      ripgrep # telescope live_grep / find_files
      fzf
    ];

    # ---------------------------------------------------------------- options
    globals = {
      mapleader = " ";
      maplocalleader = ",";
    };

    lineNumberMode = "number";
    searchCase = "smart"; # ignorecase + smartcase
    # false turns on swap, backup and writebackup; backup is forced back off
    # below to match plain Neovim (no file~ copies left next to saved files)
    preventJunkFiles = false;

    options = {
      mouse = "a";
      backup = lib.mkForce false;
      spelllang = "en_gb";

      # UI
      wrap = false;
      linebreak = true;
      showbreak = ">";
      scrolloff = 8;
      signcolumn = "yes";
      splitright = true;
      splitbelow = true;
      list = true;
      laststatus = 3;
      completeopt = "menu,menuone,noselect,preview";
      fillchars = "eob: ";
      listchars = "tab:  ,trail:·,nbsp:+";

      # Tabs, indent and folding
      expandtab = true;
      shiftwidth = 2;
      tabstop = 2;
      autoindent = true;
      foldenable = false;
      breakindent = true;

      # Performance
      updatetime = 250;
      timeoutlen = 600;
    };

    # --------------------------------------------------------------- mappings
    keymaps = [
      (mkMap "i" "jk" "<ESC>" "Exit insert mode")

      (mkMap "n" "<C-h>" "<C-w>h" "Go to the left window")
      (mkMap "n" "<C-l>" "<C-w>l" "Go to the right window")
      (mkMap "n" "<C-j>" "<C-w>j" "Go to the down window")
      (mkMap "n" "<C-k>" "<C-w>k" "Go to the up window")
      (mkMap "n" "<C-d>" "<C-d>zz" "Scroll down half a page and centre cursor")
      (mkMap "n" "<C-u>" "<C-u>zz" "Scroll up half a page and centre cursor")

      (mkMap "n" "<leader>y" "\"+y" "Yank to system register")
      (mkMap "n" "<leader>Y" "\"+y$" "Yank till end of line to system register")
      (mkMap "n" "<leader>p" "\"+p" "Put from system register")
      (mkMap "n" "<leader>P" "\"+P" "Put before from system register")

      (mkMap "v" "<leader>y" "\"+y" "Yank to system register")
      (mkMap "v" "<leader>p" "\"+p" "Put from system register")
      (mkMap "v" "<leader>P" "\"+P" "Put before from system register")

      # sunset / colorscheme
      (mkMap "n" "<leader>l" "<CMD>SunsetToggle<CR>" "Toggle sunset theme")

      # telescope
      (mkMap "n" "<leader>ff" "<CMD>Telescope find_files<CR>" "Telescope find files")
      (mkMap "n" "<leader>fa" "<CMD>Telescope find_files no_ignore=true hidden=true<CR>"
        "Telescope find all files"
      )
      (mkMap "n" "<leader><leader>" "<CMD>Telescope buffers<CR>" "Telescope buffers")
      (luaMap "n" "<leader>fg"
        "function() require('telescope').extensions.live_grep_args.live_grep_args() end"
        "Telescope live grep cwd"
      )
      (luaMap "n" "<leader>fG"
        "function() require('telescope-live-grep-args.shortcuts').grep_word_under_cursor() end"
        "Telescope grep word under cursor in cwd"
      )
      (mkMap "n" "<leader>fb" "<CMD>Telescope current_buffer_fuzzy_find<CR>"
        "Telescope find in current buffer"
      )
      (mkMap "n" "<leader>fR" "<CMD>Telescope registers initial_mode=normal<CR>" "Telescope registers")
      (mkMap "n" "<leader>fh" "<CMD>Telescope help_tags<CR>" "Telescope help tags")
      (mkMap "n" "<leader>fk" "<CMD>Telescope keymaps<CR>" "Telescope keymaps")
      (mkMap "n" "<leader>fs" "<CMD>Telescope spell_suggest<CR>" "Telescope spell suggestions")
      (mkMap "n" "<leader>fc" "<CMD>Telescope lsp_document_symbols<CR>" "Telescope LSP symbols")
      (mkMap "n" "<leader>fr" "<CMD>Telescope registers<CR>" "Telescope registers")
      (mkMap "n" "<leader>fm" "<CMD>Telescope marks<CR>" "Telescope marks")
      (mkMap "n" "<leader>f<SPACE>" "<CMD>Telescope resume<CR>" "Telescope resume last search")
      (mkMap "n" "<leader>fd" "<CMD>Telescope file_browser<CR>" "Telescope file browser")
      (mkMap "n" "<leader>fD" "<CMD>Telescope file_browser respect_gitignore=false<CR>"
        "File browser with git ignore"
      )
    ];

    # ---------------------------------------------------------- notifications
    notify.nvim-notify = {
      enable = true;
      # nvim-notify's upstream defaults (nvf otherwise uses compact/1000ms)
      setupOpts = {
        render = "default";
        timeout = 5000;
      };
    };

    # -------------------------------------------------------------- LSP + fmt
    lsp = {
      enable = true;
      formatOnSave = true;
      # The old config defined no LSP keymaps; don't add nvf's <leader>l* ones
      # (they would also make <leader>l (SunsetToggle) wait for timeoutlen).
      mappings = lib.genAttrs [
        "goToDefinition"
        "goToDeclaration"
        "goToType"
        "listImplementations"
        "listReferences"
        "nextDiagnostic"
        "previousDiagnostic"
        "openDiagnosticFloat"
        "documentHighlight"
        "listDocumentSymbols"
        "addWorkspaceFolder"
        "removeWorkspaceFolder"
        "listWorkspaceFolders"
        "listWorkspaceSymbols"
        "hover"
        "signatureHelp"
        "renameSymbol"
        "codeAction"
        "format"
        "toggleFormatOnSave"
      ] (_: null);

      servers.lua-language-server.settings.Lua = {
        runtime.version = "LuaJIT";
        diagnostics.globals = [ "vim" ];
        workspace.checkThirdParty = false;
      };
    };

    languages = {
      nix = {
        enable = true;
        lsp.servers = [
          "nil"
          "nixd"
        ];
        format = {
          enable = true;
          type = [ "nixfmt" ];
        };
        extraDiagnostics.enable = false;
      };

      lua = {
        enable = true;
        format = {
          enable = true;
          type = [ "stylua" ];
        };
      };
    };

    diagnostics = {
      enable = true;
      config = {
        virtual_text = true;
        signs = true;
        update_in_insert = false;
        underline = true;
        severity_sort = true;
        float = {
          focusable = false;
          style = "minimal";
          border = "rounded";
          source = "if_many";
          header = "";
          prefix = "";
        };
      };
    };

    luaConfigRC.lsp-log-level = ''
      vim.lsp.log.set_level("OFF")
    '';

    # ------------------------------------------------------------- completion
    autocomplete.nvim-cmp = {
      enable = true;

      # Use the mappings in setupOpts.mapping below instead of nvf's.
      mappings = lib.genAttrs [
        "complete"
        "confirm"
        "next"
        "previous"
        "close"
        "scrollDocsUp"
        "scrollDocsDown"
      ] (_: null);

      # nvim_lsp is added by the LSP module.
      sources = {
        path = "[path]";
      };

      sourcePlugins = [ pkgs.vimPlugins.cmp-cmdline ];

      format = mkLuaInline ''
        require("lspkind").cmp_format({
          mode = "symbol_text",
          maxwidth = 60,
          ellipsis_char = "...",
          before = function(entry, vim_item)
            if entry.source.name == "nvim_lsp" then
              vim_item.menu = "[" .. entry.source.source.client.name .. "]"
            else
              vim_item.menu = "[" .. entry.source.name .. "]"
            end
            return vim_item
          end,
        })
      '';

      setupOpts = {
        preselect = mkLuaInline "cmp.PreselectMode.None";
        completion.completeopt = "menu,menuone,noselect";
        # nvim-cmp's upstream default comparators
        sorting.comparators = [
          "offset"
          "exact"
          "score"
          "recently_used"
          "locality"
          "kind"
          "length"
          "order"
        ];

        mapping = {
          "<C-y>" = mkLuaInline "cmp.mapping.confirm({ select = true })";
          "<Up>" = mkLuaInline "cmp.mapping.select_prev_item()";
          "<Down>" = mkLuaInline "cmp.mapping.select_next_item()";
          "<C-p>" = mkLuaInline "cmp.mapping.select_prev_item()";
          "<C-n>" = mkLuaInline "cmp.mapping.select_next_item()";
          "<S-Up>" = mkLuaInline "cmp.mapping.scroll_docs(-5)";
          "<S-Down>" = mkLuaInline "cmp.mapping.scroll_docs(5)";
          "<C-e>" = mkLuaInline "cmp.mapping.abort()";
          "<Tab>" = mkLuaInline ''
            cmp.mapping(function(fallback)
              if cmp.visible() then
                cmp.select_next_item()
              else
                fallback()
              end
            end, { "i", "s" })
          '';
        };

        window = {
          completion = mkLuaInline "cmp.config.window.bordered()";
          documentation = mkLuaInline ''
            vim.tbl_deep_extend("force", cmp.config.window.bordered(), {
              max_height = 15,
              max_width = 60,
            })
          '';
        };
      };
    };

    # Command-line completion (runs once nvim-cmp has lazy-loaded).
    lazy.plugins.nvim-cmp.after = lib.mkAfter ''
      require("cmp").setup.cmdline(":", {
        mapping = require("cmp").mapping.preset.cmdline(),
        sources = {
          { name = "cmdline" },
          { name = "path" },
        },
      })
    '';

    # -------------------------------------------------------- plugins (extra)
    startPlugins = with pkgs.vimPlugins; [
      lspkind-nvim
      kanagawa-nvim
      plenary-nvim
      telescope-ui-select-nvim
      telescope-fzf-native-nvim
      telescope-live-grep-args-nvim
      telescope-file-browser-nvim
    ];

    extraPlugins = {
      sunset = {
        package = sunset-nvim;
        setup = ''
          require("sunset").setup({
            update_interval = 10000,
            latitude = 51.5,
            longitude = -0.13,
            sunrise_offset = 1800,
            sunset_offset = -1800,
            day_callback = function()
              vim.cmd("colorscheme kanagawa-lotus")
            end,
            night_callback = function()
              vim.cmd("colorscheme kanagawa-dragon")
            end,
          })
        '';
      };

      telescope = {
        package = pkgs.vimPlugins.telescope-nvim;
        setup = ''
          local telescope = require("telescope")
          local actions = require("telescope.actions")
          local layout = require("telescope.actions.layout")

          telescope.setup({
            defaults = {
              layout_config = {
                prompt_position = "top",
              },
              sorting_strategy = "ascending",
              dynamic_preview_title = true,
              mappings = {
                i = {
                  ["<C-S-p>"] = layout.toggle_preview,
                  ["<C-n>"] = "preview_scrolling_down",
                  ["<C-p>"] = "preview_scrolling_up",
                  ["<C-j>"] = "move_selection_next",
                  ["<C-k>"] = "move_selection_previous",
                  ["<C-Down>"] = "cycle_history_next",
                  ["<C-Up>"] = "cycle_history_prev",
                },
                n = {
                  ["<C-S-p>"] = layout.toggle_preview,
                  ["<C-n>"] = "preview_scrolling_down",
                  ["<C-p>"] = "preview_scrolling_up",
                  ["<C-Down>"] = "cycle_history_next",
                  ["<C-Up>"] = "cycle_history_prev",
                  ["q"] = "close",
                },
              },
            },
            pickers = {
              find_files = {
                follow = true,
              },
              buffers = {
                previewer = false,
                initial_mode = "normal",
                path_display = { "smart" },
                sort_mru = true,
                ignore_current_buffer = true,
                theme = "dropdown",
                mappings = {
                  n = {
                    ["x"] = actions.delete_buffer,
                  },
                },
              },
              registers = {
                initial_mode = "insert",
              },
              spell_suggest = {
                theme = "cursor",
                initial_mode = "normal",
              },
              colorscheme = {
                initial_mode = "normal",
                enable_preview = true,
              },
            },
            extensions = {
              ["ui-select"] = require("telescope.themes").get_dropdown(),
              file_browser = {
                initial_mode = "normal",
                path = "%:p:h",
                grouped = true,
                git_status = false,
              },
            },
          })

          telescope.load_extension("fzf")
          telescope.load_extension("ui-select")
          telescope.load_extension("live_grep_args")
          telescope.load_extension("file_browser")

          vim.api.nvim_create_user_command("TelescopeFileBrowser", function()
            vim.cmd("Telescope file_browser")
          end, {})
        '';
      };
    };
  };
}
