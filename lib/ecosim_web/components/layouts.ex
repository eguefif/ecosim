defmodule EcosimWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use EcosimWeb, :html

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://phoenix.hexdocs.pm/scopes.html)"

  attr :lock_locale, :boolean,
    default: false,
    doc: """
    disable the language toggle while the page is shown. Use it on pages that
    run a simulation: switching language reloads the page, which stops the
    simulation.
    """

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <main class="px-4 sm:px-6 lg:px-8">
      <div class="mx-auto max-w-2xl space-y-4">
        {render_slot(@inner_block)}
      </div>
    </main>

    <.flash_group flash={@flash} />
    <.locale_lock :if={@lock_locale} />
    """
  end

  @doc """
  Disables the language toggles (`locale_toggle/1`) while it is on the page.

  The toggles are in the root layout, which LiveView never re-renders, so a
  hook locks them when it mounts and unlocks them when it is destroyed, e.g.
  when navigating to a page without it.
  """
  def locale_lock(assigns) do
    ~H"""
    <div
      id="locale-lock"
      hidden
      phx-hook=".LocaleLock"
      data-message={gettext("The language cannot be changed during a simulation.")}
    >
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".LocaleLock">
      export default {
        mounted() { this.lock(true) },
        destroyed() { this.lock(false) },
        lock(locked) {
          document.querySelectorAll("[data-locale-toggle]").forEach(toggle => {
            toggle.toggleAttribute("data-locked", locked)
            if (locked) {
              toggle.setAttribute("title", this.el.dataset.message)
            } else {
              toggle.removeAttribute("title")
            }
            toggle.querySelectorAll("a").forEach(link => {
              if (locked) {
                link.setAttribute("aria-disabled", "true")
                link.setAttribute("tabindex", "-1")
              } else {
                link.removeAttribute("aria-disabled")
                link.removeAttribute("tabindex")
              }
            })
          })
        }
      }
    </script>
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  @doc """
  Provides dark vs light theme toggle based on themes defined in app.css.

  See <head> in root.html.heex which applies the theme before page load.
  """
  def theme_toggle(assigns) do
    ~H"""
    <div class="card relative flex flex-row items-center border-2 border-base-300 bg-base-300 rounded-full">
      <div class="absolute w-1/3 h-full rounded-full border-1 border-base-200 bg-base-100 brightness-200 left-0 [[data-theme=light]_&]:left-1/3 [[data-theme=dark]_&]:left-2/3 [[data-theme-source=system]_&]:!left-0 transition-[left]" />

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="system"
      >
        <.icon name="hero-computer-desktop-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
      >
        <.icon name="hero-sun-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>
    </div>
    """
  end

  @doc """
  Provides a language selector (French / English).

  Each option links to the locale controller, which stores the choice in the
  session and redirects back to the current page. It is disabled on pages
  that render `locale_lock/1`.
  """
  attr :locale, :string, default: nil

  attr :id_prefix, :string,
    default: "locale",
    doc: "prefix of the DOM ids, to render the toggle more than once on a page"

  def locale_toggle(assigns) do
    assigns =
      assigns
      |> assign_new(:current, fn -> assigns.locale || Gettext.get_locale(EcosimWeb.Gettext) end)
      |> assign(:locales, [{"fr", "FR", "Français"}, {"en", "EN", "English"}])

    ~H"""
    <div
      id={"#{@id_prefix}-toggle"}
      data-locale-toggle
      class="card relative flex flex-row items-center border-2 border-base-300 bg-base-300 rounded-full"
      aria-label={gettext("Language")}
    >
      <div class={[
        "absolute w-1/2 h-full rounded-full border-1 border-base-200 bg-base-100 brightness-200 transition-[left]",
        if(@current == "en", do: "left-1/2", else: "left-0")
      ]} />

      <.link
        :for={{code, short, name} <- @locales}
        id={"#{@id_prefix}-#{code}"}
        href={~p"/locale/#{code}"}
        hreflang={code}
        lang={code}
        title={name}
        aria-current={@current == code && "true"}
        class={[
          "relative flex justify-center w-1/2 px-2 py-1 text-xs font-semibold tracking-wide cursor-pointer transition-opacity",
          if(@current == code, do: "opacity-100", else: "opacity-60 hover:opacity-100")
        ]}
      >
        {short}
      </.link>
    </div>
    """
  end
end
