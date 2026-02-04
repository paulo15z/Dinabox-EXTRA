require 'sketchup.rb'
require 'json'

module ComplementoDina
  module Lib

    def self.abrir_rastreador
      dialog = UI::HtmlDialog.new({
        :dialog_title => "DinaBox: Inspetor de Engenharia (Manutenção)",
        :preferences_key => "com.complemento.dinabox.inspector",
        :scrollable => true,
        :resizable => true,
        :width => 500,
        :height => 700,
        :style => UI::HtmlDialog::STYLE_DIALOG
      })

      sel = Sketchup.active_model.selection[0]
      unless sel
        UI.messagebox("Selecione uma peça ou módulo para inspecionar!")
        return
      end

      # Gera os dados da árvore "Subindo" (Trace Up)
      dados_trace = self.trace_up(sel)

      html = <<-HTML
      <!DOCTYPE html>
      <html>
      <head>
        <meta charset="UTF-8">
        <style>
          body { background: #1e1e1e; color: #d4d4d4; font-family: 'Segoe UI', sans-serif; padding: 10px; }
          .step { border-left: 2px solid #007acc; margin-bottom: 15px; padding-left: 15px; position: relative; }
          .step::before { content: '●'; position: absolute; left: -6px; top: 0; color: #007acc; background: #1e1e1e; }
          .level-name { font-weight: bold; color: #569cd6; font-size: 14px; margin-bottom: 5px; }
          .attr-box { background: #252526; border-radius: 4px; padding: 8px; font-family: 'Consolas', monospace; font-size: 11px; }
          .formula-line { margin-bottom: 3px; border-bottom: 1px solid #333; padding-bottom: 2px; }
          .key { color: #9cdcfe; }
          .val { color: #ce9178; }
          .highlight { color: #dcdcaa; }
          h3 { color: #fff; font-size: 16px; border-bottom: 1px solid #444; padding-bottom: 10px; }
          .info { color: #888; font-size: 11px; font-style: italic; }
        </style>
      </head>
      <body>
        <h3>Rastreamento de Dependência</h3>
        <p class="info">Mostrando do Componente Selecionado para o Pai (Top-Down)</p>
        <div id="content"></div>

        <script>
          const steps = #{dados_trace.to_json};
          const content = document.getElementById('content');

          steps.forEach(step => {
            const div = document.createElement('div');
            div.className = 'step';
            
            let attrsHtml = '';
            for (let k in step.attrs) {
              attrsHtml += `<div class="formula-line"><span class="key">${k}:</span> <span class="val">${step.attrs[k]}</span></div>`;
            }

            div.innerHTML = `
              <div class="level-name">${step.name}</div>
              <div class="attr-box">${attrsHtml || '<span style="color:#666">Sem fórmulas nesta camada</span>'}</div>
            `;
            content.appendChild(div);
          });
        </script>
      </body>
      </html>
      HTML

      dialog.set_html(html)
      dialog.show
    end

    # Função que sobe a hierarquia pegando os dados
    def self.trace_up(entity, list = [])
      # Pega atributos da camada atual
      attrs = {}
      dict = entity.attribute_dictionary("dynamic_attributes")
      if dict
        dict.each { |k, v| attrs[k.to_s.gsub("_formula","").gsub("_","")] = v.to_s if k.to_s.include?("formula") }
      end

      name = entity.name.empty? ? (entity.respond_to?(:definition) ? entity.definition.name : "Nível") : entity.name
      
      # Adiciona no início da lista (para o pai ficar no topo visual)
      list.unshift({ name: name, attrs: attrs })

      # Se tiver pai e o pai não for o Model, continua subindo
      parent = entity.parent
      if parent && parent.respond_to?(:instances) && parent.instances.first
        trace_up(parent.instances.first, list)
      elsif entity.respond_to?(:parent) && entity.parent.is_a?(Sketchup::Model)
        return list
      else
        return list
      end
    end
  end

  unless file_loaded?(__FILE__)
    UI.menu("Plugins").add_item("Rastrear Dependências") { Lib.abrir_rastreador }
    file_loaded(__FILE__)
  end
end