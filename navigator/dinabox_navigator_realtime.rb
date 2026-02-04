require 'sketchup.rb'
require 'json'

module Manus
  module DinaboxNavigator

    class MySelectionObserver < Sketchup::SelectionObserver
      def onSelectionBulkChange(selection)
        DinaboxNavigator.update_ui_from_selection(selection)
      end
      
      def onSelectionCleared(selection)
        DinaboxNavigator.clear_ui
      end
    end

    class << self
      attr_accessor :dialog, :observer

      def show_dialog
        options = {
          :dialog_title => "Dinabox Real-Time Navigator",
          :preferences_key => "com.manus.dinabox_navigator_rt",
          :scrollable => true,
          :resizable => true,
          :width => 450,
          :height => 700,
          :style => UI::HtmlDialog::STYLE_DIALOG
        }
        @dialog = UI::HtmlDialog.new(options)
        
        html_path = File.join(File.dirname(__FILE__), 'ui_realtime.html')
        @dialog.set_file(html_path)
        
        # Callback to select part in model from UI
        @dialog.add_action_callback("select_in_model") { |action_context, entity_id|
          select_entity_by_id(entity_id)
        }

        @dialog.show
        
        # Attach observer to track selection changes
        attach_observer
      end

      def attach_observer
        @observer ||= MySelectionObserver.new
        Sketchup.active_model.selection.remove_observer(@observer)
        Sketchup.active_model.selection.add_observer(@observer)
      end

      def update_ui_from_selection(selection)
        return unless @dialog && @dialog.visible?
        
        # We take the first selected item as the root for our tree
        entity = selection.first
        return if entity.nil?

        data = entity_to_hash(entity)
        json_data = data.to_json
        @dialog.execute_script("updateHierarchy(#{json_data})")
      end

      def clear_ui
        return unless @dialog && @dialog.visible?
        @dialog.execute_script("clearHierarchy()")
      end

      def entity_to_hash(entity)
        # Basic info
        name = entity.name.empty? ? (entity.is_a?(Sketchup::ComponentInstance) ? entity.definition.name : entity.typename) : entity.name
        
        hash = {
          :name => name,
          :id => entity.entityID,
          :attributes => {},
          :children => []
        }

        # Get attributes from 'dynamic_attributes' dictionary (standard for Dinabox/DC)
        dict = entity.attribute_dictionary('dynamic_attributes')
        if dict
          dict.each do |key, value|
            # We only want the formula or value, skipping internal DC keys if needed
            next if key.start_with?('_') && !key.end_with?('_formula')
            hash[:attributes][key] = value.to_s
          end
        end

        # If it's a component or group, look for children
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
        model = Sketchup.active_model
        # Find entity by ID in the model
        # Note: entityID is session-specific. For a more robust solution, use persistent IDs if available.
        entity = model.find_entity_by_id(entity_id)
        
        if entity
          model.selection.remove_observer(@observer) # Temporarily remove to avoid loop
          model.selection.clear
          model.selection.add(entity)
          model.active_view.zoom(entity)
          model.selection.add_observer(@observer)
        end
      end
    end

    # Add menu item
    unless file_loaded?(__FILE__)
      menu = UI.menu("Plugins")
      menu.add_item("Dinabox Real-Time Navigator") { self.show_dialog }
      file_loaded(__FILE__)
    end

  end
end
