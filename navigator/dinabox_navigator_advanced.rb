require 'sketchup.rb'
require 'json'

module Manus
  module DinaboxNavigator

    class DependencyTool
      def initialize(points)
        @points = points # Array of [start_point, end_point]
      end

      def draw(view)
        view.drawing_color = "red"
        view.line_width = 3
        @points.each do |p1, p2|
          view.draw(GL_LINES, p1, p2)
          # Draw a small point at the end
          view.draw_points(p2, 10, 1, "red")
        end
      end
    end

    class MySelectionObserver < Sketchup::SelectionObserver
      def onSelectionBulkChange(selection)
        DinaboxNavigator.update_ui_from_selection(selection)
      end
      def onSelectionCleared(selection)
        DinaboxNavigator.clear_ui
      end
    end

    class << self
      attr_accessor :dialog, :observer, :current_tool

      def show_dialog
        options = {
          :dialog_title => "Dinabox Advanced Navigator",
          :preferences_key => "com.manus.dinabox_navigator_adv",
          :scrollable => true,
          :resizable => true,
          :width => 500,
          :height => 800,
          :style => UI::HtmlDialog::STYLE_DIALOG
        }
        @dialog = UI::HtmlDialog.new(options)
        
        html_path = File.join(File.dirname(__FILE__), 'ui_advanced.html')
        @dialog.set_file(html_path)
        
        @dialog.add_action_callback("select_in_model") { |action_context, entity_id|
          select_entity_by_id(entity_id)
        }

        @dialog.add_action_callback("trace_dependency") { |action_context, entity_id, formula|
          trace_dependency(entity_id, formula)
        }

        @dialog.add_action_callback("clear_trace") { |action_context|
          clear_trace
        }

        @dialog.show
        attach_observer
      end

      def attach_observer
        @observer ||= MySelectionObserver.new
        Sketchup.active_model.selection.remove_observer(@observer)
        Sketchup.active_model.selection.add_observer(@observer)
      end

      def update_ui_from_selection(selection)
        return unless @dialog && @dialog.visible?
        entity = selection.first
        return if entity.nil?
        data = entity_to_hash(entity)
        @dialog.execute_script("updateHierarchy(#{data.to_json})")
      end

      def clear_ui
        return unless @dialog && @dialog.visible?
        @dialog.execute_script("clearHierarchy()")
      end

      def entity_to_hash(entity)
        name = entity.name.empty? ? (entity.is_a?(Sketchup::ComponentInstance) ? entity.definition.name : entity.typename) : entity.name
        hash = { :name => name, :id => entity.entityID, :attributes => {}, :children => [] }
        
        dict = entity.attribute_dictionary('dynamic_attributes')
        if dict
          dict.each do |key, value|
            next if key.start_with?('_') && !key.end_with?('_formula')
            hash[:attributes][key] = value.to_s
          end
        end

        if entity.is_a?(Sketchup::ComponentInstance) || entity.is_a?(Sketchup::Group)
          definition = entity.is_a?(Sketchup::ComponentInstance) ? entity.definition : entity.entities.parent
          definition.entities.each do |child|
            if child.is_a?(Sketchup::ComponentInstance) || child.is_a?(Sketchup::Group)
              hash[:children] << entity_to_hash(child)
            end
          end
        end
        hash
      end

      def select_entity_by_id(entity_id)
        entity = Sketchup.active_model.find_entity_by_id(entity_id)
        if entity
          Sketchup.active_model.selection.remove_observer(@observer)
          Sketchup.active_model.selection.clear
          Sketchup.active_model.selection.add(entity)
          Sketchup.active_model.view.zoom(entity)
          Sketchup.active_model.selection.add_observer(@observer)
        end
      end

      def trace_dependency(entity_id, formula)
        model = Sketchup.active_model
        child_entity = model.find_entity_by_id(entity_id)
        return unless child_entity

        # Parse formula for "parent!" or "Component_Name!"
        # Regex to find references like parent!LenX or Base!LenY
        refs = formula.scan(/([a-zA-Z0-9_]+)!/)
        points = []

        refs.each do |ref_name_arr|
          ref_name = ref_name_arr[0]
          parent_entity = nil

          if ref_name.downcase == "parent"
            parent_entity = child_entity.parent.instances.first rescue nil
          else
            # Search for component by name
            model.entities.each do |e|
              if (e.is_a?(Sketchup::ComponentInstance) || e.is_a?(Sketchup::Group)) && e.name == ref_name
                parent_entity = e
                break
              end
            end
          end

          if parent_entity
            p1 = parent_entity.bounds.center
            p2 = child_entity.bounds.center
            points << [p1, p2]
          end
        end

        if points.any?
          @current_tool = DependencyTool.new(points)
          model.select_tool(@current_tool)
          UI.status_text = "Mostrando dependências para: #{formula}"
        else
          UI.messagebox("Nenhuma referência externa encontrada nesta fórmula.")
        end
      end

      def clear_trace
        Sketchup.active_model.select_tool(nil)
        @current_tool = nil
        UI.status_text = ""
      end
    end

    unless file_loaded?(__FILE__)
      UI.menu("Plugins").add_item("Dinabox Advanced Navigator") { self.show_dialog }
      file_loaded(__FILE__)
    end
  end
end
