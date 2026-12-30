# frozen_string_literal: true

RSpec.describe Hipparchus::Layout::Packing do
  let(:spacing) { Hipparchus::Layout::Spacing.new(group_gap: 10) }

  def group(*frames, lines: [])
    Hipparchus::Layout::RoutedGroup.new(frames: frames, lines: lines)
  end

  def line(*corners)
    points = corners.map { |x, y| Hipparchus::IR::Layout::Point.new(x: x, y: y) }
    Hipparchus::IR::Layout::Line.new(relationship: relationship("a", "a"), points: points)
  end

  def corners_of(diagram)
    diagram.frames.to_h { |placed| [placed.box.table, [placed.left, placed.top]] }
  end

  it "moves a lone group's top-left corner to (0, 0)" do
    group = group(frame("a", 100, 50, left: 30, top: 20))
    diagram = described_class.call([group], spacing: spacing)

    expect(corners_of(diagram)).to eq("a" => [0, 0])
    expect([diagram.width, diagram.height]).to eq([100, 50])
  end

  it "keeps a group's boxes where they are relative to each other" do
    diagram = described_class.call(
      [group(frame("a", 100, 50, left: 40), frame("b", 100, 50, top: 100))], spacing: spacing
    )

    expect(corners_of(diagram)).to eq("a" => [40, 0], "b" => [0, 100])
  end

  it "puts two groups side by side, tops aligned, a gap apart" do
    group_a = group(frame("a", 100, 100))
    group_b = group(frame("b", 100, 100))
    diagram = described_class.call([group_a, group_b], spacing: spacing)

    expect(corners_of(diagram)).to eq("a" => [0, 0], "b" => [110, 0])
    expect([diagram.width, diagram.height]).to eq([210, 100])
  end

  it "starts a new shelf below the tallest group when that's more page-shaped" do
    groups = [group(frame("a", 100, 150)), group(frame("b", 100, 100)),
              group(frame("c", 100, 100)), group(frame("d", 100, 100))]
    diagram = described_class.call(groups, spacing: spacing)

    expect(corners_of(diagram)).to eq("a" => [0, 0], "b" => [110, 0], "c" => [220, 0], "d" => [0, 160])
    expect([diagram.width, diagram.height]).to eq([320, 260])
  end

  it "moves lines with their group" do
    groups = [group(frame("a", 100, 100)), group(frame("b", 100, 100), lines: [line([50, 100], [50, 120])])]
    diagram = described_class.call(groups, spacing: spacing)

    expect(diagram.lines.first.points.map { |point| [point.x, point.y] }).to eq([[160, 100], [160, 120]])
  end

  it "counts a line that reaches past the group's boxes" do
    loop_line = line([0, 10], [-8, 10], [-8, 30], [0, 30])
    diagram = described_class.call([group(frame("a", 100, 50), lines: [loop_line])], spacing: spacing)

    expect(corners_of(diagram)).to eq("a" => [8, 0])
    expect(diagram.lines.first.points.map(&:x)).to eq([8, 0, 0, 8])
    expect(diagram.width).to eq(108)
  end

  it "makes an empty diagram from no groups" do
    diagram = described_class.call([])

    expect([diagram.frames, diagram.lines, diagram.width, diagram.height]).to eq([[], [], 0, 0])
  end
end
