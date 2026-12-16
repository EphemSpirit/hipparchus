# frozen_string_literal: true

RSpec.describe Hipparchus::Layout::Cycles do
  # [upper, lower] for each directed edge, in relationship order.
  def pairs(edges)
    edges.map { |edge| [edge.upper, edge.lower] }
  end

  # Kahn's algorithm: repeatedly remove tables with nothing above them. If
  # every table goes, there was no cycle.
  def acyclic?(group, edges)
    above_count = group.to_h { |table_name| [table_name, 0] }
    edges.each { |edge| above_count[edge.lower] += 1 }
    ready = group.select { |table_name| above_count[table_name].zero? }
    removed = 0
    until ready.empty?
      table_name = ready.pop
      removed += 1
      edges.select { |edge| edge.upper == table_name }.each do |edge|
        above_count[edge.lower] -= 1
        ready << edge.lower if above_count[edge.lower].zero?
      end
    end
    removed == group.size
  end

  describe "without cycles" do
    it "puts every parent above its child" do
      edges = described_class.call(%w[a b c], [relationship("b", "a"), relationship("c", "b")])
      expect(pairs(edges)).to eq([%w[a b], %w[b c]])
      expect(edges.none?(&:reversed?)).to be(true)
    end

    it "puts the parent above even when the child comes first in the schema" do
      edges = described_class.call(%w[a b], [relationship("a", "b")])
      expect(pairs(edges)).to eq([%w[b a]])
    end

    it "flips nothing in a diamond, where two paths meet without forming a cycle" do
      # a is the parent of b and c; both are parents of d
      relationships = [relationship("b", "a"), relationship("c", "a"), relationship("d", "b"), relationship("d", "c")]
      edges = described_class.call(%w[a b c d], relationships)
      expect(edges.none?(&:reversed?)).to be(true)
    end

    it "keeps each of several relationships between the same two tables" do
      edges = described_class.call(%w[a b], [relationship("b", "a"), relationship("b", "a")])
      expect(pairs(edges)).to eq([%w[a b], %w[a b]])
    end
  end

  describe "with cycles" do
    it "flips one side of a pair of tables that reference each other" do
      edges = described_class.call(%w[a b], [relationship("a", "b"), relationship("b", "a")])
      expect(pairs(edges)).to eq([%w[a b], %w[a b]])
      expect(edges.map(&:reversed?)).to eq([true, false])
    end

    it "flips exactly one edge of a three-table loop" do
      # b -> a, c -> b, a -> c (parent -> child): a loop through all three
      relationships = [relationship("a", "b"), relationship("b", "c"), relationship("c", "a")]
      edges = described_class.call(%w[a b c], relationships)
      expect(edges.map(&:reversed?)).to eq([true, false, false])
      expect(pairs(edges)).to eq([%w[a b], %w[c b], %w[a c]])
    end

    it "leaves no cycle in a tangle of overlapping loops" do
      group = %w[a b c d e]
      relationships = [
        relationship("a", "b"), relationship("b", "c"), relationship("c", "a"),
        relationship("c", "d"), relationship("d", "e"), relationship("e", "c"),
        relationship("e", "a"), relationship("b", "e")
      ]
      edges = described_class.call(group, relationships)
      expect(acyclic?(group, edges)).to be(true)
    end

    it "only ever changes an edge's direction, never which tables it joins" do
      relationships = [relationship("a", "b"), relationship("b", "c"), relationship("c", "a")]
      edges = described_class.call(%w[a b c], relationships)
      edges.each do |edge|
        expect([edge.upper, edge.lower]).to contain_exactly(edge.relationship.from_table, edge.relationship.to_table)
      end
    end
  end

  describe "what's left out" do
    it "leaves out a self-reference" do
      edges = described_class.call(%w[a b], [relationship("a", "a"), relationship("b", "a")])
      expect(pairs(edges)).to eq([%w[a b]])
    end

    it "leaves out a relationship with a table outside the group" do
      edges = described_class.call(%w[a b], [relationship("b", "a"), relationship("c", "a")])
      expect(pairs(edges)).to eq([%w[a b]])
    end

    it "returns nothing for a table on its own" do
      expect(described_class.call(%w[a], [])).to eq([])
    end
  end
end
