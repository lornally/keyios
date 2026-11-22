# frozen_string_literal: true

require_relative "cat/data"

module Cat
  # 关键词 → SVG；未知关键词返回 nil。
  def self.svg(keyword)
    name = KEYWORDS[keyword]
    name && ICONS[name]
  end
end
