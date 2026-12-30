# frozen_string_literal: true

RSpec.describe Hipparchus::Layout::Components do
  # Table names are given in schema order.
  def components(names, relationships)
    described_class.call(schema(*names.map { |name| table(name) }, relationships: relationships))
  end

  it "puts every table in its own group when there are no relationships" do
    expect(components(%w[a b c], [])).to eq([%w[a], %w[b], %w[c]])
  end

  it "groups two tables linked by a relationship" do
    expect(components(%w[authors books], [relationship("books", "authors")])).to eq([%w[authors books]])
  end

  it "groups tables linked only indirectly, through a chain" do
    # c -> b -> a: a and c share no relationship but are in the same group
    comps = components(%w[a b c], [relationship("b", "a"), relationship("c", "b")])
    expect(comps).to eq([%w[a b c]])
  end

  it "groups tables that only share a parent" do
    # both point at a; neither points at the other
    comps = components(%w[a b c], [relationship("b", "a"), relationship("c", "a")])
    expect(comps).to eq([%w[a b c]])
  end

  it "keeps unrelated groups apart" do
    groups = components(%w[a b c d], [relationship("b", "a"), relationship("d", "c")])
    expect(groups).to eq([%w[a b], %w[c d]])
  end

  it "doesn't let a self-reference join a table to anything" do
    comps = components(%w[a b], [relationship("a", "a")])
    expect(comps).to eq([%w[a], %w[b]])
  end

  it "handles several relationships between the same two tables" do
    comps = components(%w[a b],
                       [relationship("b", "a"), relationship("b", "a"), relationship("a", "b")])
    expect(comps).to eq([%w[a b]])
  end

  it "handles a cycle" do
    comps = components(%w[a b c],
                       [relationship("a", "b"), relationship("b", "c"), relationship("c", "a")])
    expect(comps).to eq([%w[a b c]])
  end

  it "ignores a relationship to a table that isn't in the schema" do
    comps = components(%w[a b], [relationship("a", "elsewhere")])
    expect(comps).to eq([%w[a], %w[b]])
  end

  describe "ordering" do
    it "lists larger groups first" do
      groups = components(%w[a b c d e], [relationship("d", "c"), relationship("e", "d")])
      expect(groups).to eq([%w[c d e], %w[a], %w[b]])
    end

    it "keeps groups of equal size in the order of their first table in the schema" do
      groups = components(%w[a b c d], [relationship("d", "b"), relationship("c", "a")])
      expect(groups).to eq([%w[a c], %w[b d]])
    end

    it "keeps tables inside a group in schema order, whichever way the relationships point" do
      groups = components(%w[a b c], [relationship("a", "c"), relationship("c", "b")])
      expect(groups).to eq([%w[a b c]])
    end
  end
end
