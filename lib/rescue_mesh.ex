defmodule RescueMesh do
  @moduledoc "RescueMash: comunicação local distribuída entre nós de uma LAN."

  @doc "Versão da aplicação, lida da especificação OTP (fonte única: mix.exs)."
  def version do
    case Application.spec(:rescue_mesh, :vsn) do
      nil -> "dev"
      vsn -> List.to_string(vsn)
    end
  end
end
