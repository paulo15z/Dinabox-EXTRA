require 'sketchup.rb'
require 'json'

module Manus
  module DinaboxNavigator

    class DependencyTool
      def initialize(chains)
        @chains = chains # Array of { :points => [[p1, p2], ...], :color => "red" }
      end

      def draw(view)
        @chains.each do |chain|
          view.drawing_color = chain[:color]
          view.line_width = 3
          chain[:points].each do |p1, p2|
            view.draw(GL_LINES, p1, p2)
            view.draw_points(p2, 8, 1, chain[:color])
          end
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
          :dialog_title => "Dinabox Deep Trace Navigator",
          :preferences_key => "com.manus.dinabox_navigator_deep",
          :scrollable => true, :resizable => true, :width => 550, :height => 850,
          :style => UI::HtmlDialog::STYLE_DIALOG
        }
        @dialog = UI::HtmlDialog.new(options)
        @dialog.set_file(File.join(File.dirname(__FILE__), 'ui_deep_trace.html'))
        
        @dialog.add_action_callback("select_in_model") { |ac, id| select_entity_by_id(id) }
        @dialog.add_action_callback("deep_trace") { |ac, id, attr_name, formula| deep_trace(id, attr_name, formula) }
        @dialog.add_action_callback("clear_trace") { |ac| clear_trace }
        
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
            # Get current value too
            val_key = key.sub('_formula', '')
            current_val = dict[val_key] || "N/A"
            hash[:attributes][key] = { :formula => value.to_s, :value => current_val.to_s }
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

      def deep_trace(entity_id, attr_name, formula)
        model = Sketchup.active_model
        start_entity = model.find_entity_by_id(entity_id)
        return unless start_entity

        trace_results = []
        visual_chains = []
        
        # Recursive function to trace
        trace_step = lambda do |current_entity, current_formula, depth|
          return if depth > 10 # Safety limit
          
          # Find references like parent!LenX or Component!Attr
          refs = current_formula.scan(/([a-zA-Z0-9_]+)!([a-zA-Z0-9_]+)/)
          
          refs.each do |ref_comp, ref_attr|
            target_entity = nil
            if ref_comp.downcase == "parent"
              target_entity = current_entity.parent.instances.first rescue nil
            else
              model.entities.each { |e| (target_entity = e; break) if e.name == ref_comp }
            end

            if target_entity
              # Get the formula of the referenced attribute
              t_dict = target_entity.attribute_dictionary('dynamic_attributes')
              t_formula = t_dict["#{ref_attr.downcase}_formula"] rescue nil
              t_value = t_dict[ref_attr.downcase] rescue "N/A"
              
              step_info = {
                :from => current_entity.name,
                :to => target_entity.name,
                :attr => ref_attr,
                :value => t_value.to_s,
                :formula => t_formula.to_s,
                :depth => depth
              }
              trace_results << step_info
              
              # Add to visual chain
              visual_chains << { 
                :points => [[target_entity.bounds.center, current_entity.bounds.center]], 
                :color => depth == 1 ? "red" : "orange" 
              }

              # Recurse if the target also has a formula
              if t_formula && t_formula.include?('!')
                trace_step.call(target_entity, t_formula, depth + 1)
              end
            end
          end
        end

        trace_step.call(start_entity, formula, 1)

        if trace_results.any?
          @current_tool = DependencyTool.new(visual_chains)
          model.select_tool(@current_tool)
          @dialog.execute_script("showTraceResults(#{trace_results.to_json})")
        else
          UI.messagebox("Nenhuma dependência externa encontrada para esta fórmula.")
        end
      end

      def clear_trace
        Sketchup.active_model.select_tool(nil)
        @current_tool = nil
      end
    end

    unless file_loaded?(__FILE__)
      UI.menu("Plugins").add_item("Dinabox Deep Trace") { self.show_dialog }
      file_loaded(__FILE__)
    end
  end
end
