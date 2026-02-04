require 'sketchup.rb'
require 'json'

module ComplementoDina
  module Lib

    def self.abrir_mapa_mental
      dialog = UI::HtmlDialog.new({
        :dialog_title => "Mapa de Estrutura DinaBox",
        :preferences_key => "com.complemento.dinabox",
        :scrollable => true,
        :resizable => true,
        :width => 800,
        :height => 600,
        :style => UI::HtmlDialog::STYLE_DIALOG
      })

      # Gera o código Mermaid baseado na estrutura
      sel = Sketchup.active_model.selection[0]
      unless sel
        UI.messagebox("Selecione um módulo!")
        return
      end

      corpo_diagrama = "graph LR\n"
      corpo_diagrama += self.gerar_mermaid_syntax(sel)

      html = <<-HTML
        <!DOCTYPE html>
        <html>
        <head>
          <script src="https://cdn.jsdelivr.net/npm/mermaid/dist/mermaid.min.js"></script>
          <style>
            body { font-family: sans-serif; background: #f4f4f4; display: flex; justify-content: center; }
            #diagrama { width: 100%; height: 100vh; }
          </style>
        </head>
        <body>
          <div class="mermaid" id="diagrama">
            #{corpo_diagrama}
          </div>
          <script>
            mermaid.initialize({ startOnLoad: true, theme: 'neutral' });
          </script>
        </body>
        </html>
      HTML

      dialog.set_html(html)
      dialog.show
    end

    def self.gerar_mermaid_syntax(entity, lines = [])
      id_atual = entity.persistent_id
      nome_atual = entity.name.empty? ? "Peca_#{id_atual}" : entity.name
      
      # Adiciona relações de fórmulas como sub-nós ou labels
      dict = entity.attribute_dictionary("dynamic_attributes")
      if dict
        dict.each do |k, v|
          if k.start_with?("_") && k.include?("formula")
            label = k.gsub("_formula", "").gsub("_", "")
            # Criamos um nó para a variável
            var_id = "v\#{id_atual}_\#{label}"
            lines << "\#{id_atual} --- \#{var_id}([\#{label}: \#{v}])"
          end
        end
      end

      # Recursividade para os filhos
      definition = entity.is_a?(Sketchup::ComponentInstance) ? entity.definition : entity
      definition.entities.each do |child|
        if child.respond_to?(:attribute_dictionary) && child.attribute_dictionary("dynamic_attributes")
          id_filho = child.persistent_id
          nome_filho = child.name.empty? ? "Sub_\#{id_filho}" : child.name
          lines << "\#{id_atual}[#{nome_atual}] --> \#{id_filho}[#{nome_filho}]"
          gerar_mermaid_syntax(child, lines)
        end
      end
      lines.join("\n")
    end
  end

  unless file_loaded?(__FILE__)
    UI.menu("Plugins").add_item("Mapa Mental DinaBox") { Lib.abrir_mapa_mental }
    file_loaded(__FILE__)
  end
end