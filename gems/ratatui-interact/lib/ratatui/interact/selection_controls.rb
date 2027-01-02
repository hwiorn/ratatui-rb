# frozen_string_literal: true

require "ratatui"

module Ratatui
  module Interact
    # Bounded keyboard selection with an explicit activation callback.
    class Select
      attr_reader :selected

      def initialize(items, &callback)
        @items = items.dup.freeze
        @selected = @items.empty? ? nil : 0
        @callback = callback
      end

      def handle_key(event)
        return false unless event[:type] == :key && event[:kind] != :release
        return false unless Array(event[:modifiers]).empty?
        return false if @selected.nil?

        case event[:key]
        when :up then @selected = [@selected - 1, 0].max
        when :down then @selected = [@selected + 1, @items.length - 1].min
        when :enter then @callback.call(@items[@selected]) if @callback
        else return false
        end
        true
      end

      def render(target, area)
        return self if area.empty?

        draw(target, area, @selected.nil? ? "" : @items[@selected].to_s)
        self
      end

      private

      def draw(target, area, text)
        paragraph = Ratatui::Widgets::Paragraph.new(text)
        if target.is_a?(Ratatui::Buffer)
          paragraph.render(area, target)
        else
          target.render_widget(paragraph, area)
        end
      end
    end

    # A vertically rendered Select. Scrolls to keep its selection visible.
    class ListPicker < Select
      def render(target, area)
        return self if area.empty?

        offset = [(@selected || 0) - area.height + 1, 0].max
        lines = @items.drop(offset).first(area.height).each_with_index.map do |item, index|
          "#{offset + index == @selected ? ">" : " "} #{item}"
        end
        draw(target, area, lines.join("\n"))
        self
      end
    end

    # A tree with explicit left/right branch expansion and visible-row selection.
    # Nodes are hashes with :label and optional :children arrays.
    class TreeView
      def initialize(nodes)
        @roots = copy_nodes(nodes)
        @expanded = {}
        @selected = @roots.empty? ? nil : 0
      end

      def visible_labels
        visible.map { |node, _depth| node[:label] }
      end

      def selected_label
        row = @selected && visible[@selected]
        row && row[0][:label]
      end

      def handle_key(event)
        return false unless event[:type] == :key && event[:kind] != :release
        return false unless Array(event[:modifiers]).empty?
        return false if @selected.nil?

        rows = visible
        node = rows[@selected][0]
        case event[:key]
        when :up then @selected = [@selected - 1, 0].max
        when :down then @selected = [@selected + 1, rows.length - 1].min
        when :right
          return true if node[:children].empty?

          @visible = nil unless @expanded[node.object_id]
          @expanded[node.object_id] = true
        when :left then @visible = nil if @expanded.delete(node.object_id)
        else return false
        end
        true
      end

      def render(target, area)
        return self if area.empty?

        offset = [(@selected || 0) - area.height + 1, 0].max
        lines = visible.drop(offset).first(area.height).each_with_index.map do |(node, depth), index|
          marker = node[:children].empty? ? " " : (@expanded[node.object_id] ? "-" : "+")
          "#{offset + index == @selected ? ">" : " "} #{"  " * depth}#{marker} #{node[:label]}"
        end
        paragraph = Ratatui::Widgets::Paragraph.new(lines.join("\n"))
        if target.is_a?(Ratatui::Buffer)
          paragraph.render(area, target)
        else
          target.render_widget(paragraph, area)
        end
        self
      end

      private

      def copy_nodes(nodes)
        nodes.map do |node|
          { label: node.fetch(:label).to_s.dup.freeze,
            children: copy_nodes(node.fetch(:children, [])) }.freeze
        end.freeze
      end

      # The rows of the open branches, kept until a branch opens or closes.
      def visible
        @visible ||= walk(@roots, 0, [])
      end

      def walk(nodes, depth, rows)
        nodes.each do |node|
          rows << [node, depth]
          walk(node[:children], depth + 1, rows) if @expanded[node.object_id]
        end
        rows
      end
    end
  end
end
