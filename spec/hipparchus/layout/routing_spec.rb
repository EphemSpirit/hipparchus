# frozen_string_literal: true

RSpec.describe Hipparchus::Layout::Routing do
  # Runs the whole layout on tables given as name => column names, and
  # returns the lines, each table's frame and the placement.
  def lay_out(columns, relationships)
    layout = Hipparchus::Layout
    group = columns.keys
    tables = group.map { |name| table(name, columns: columns[name].map { |column_name| column(column_name) }) }
    boxes = layout::Sizing.call(schema(*tables))
    edges = layout::Cycles.call(group, relationships)
    graph = layout::Crossings.call(layout::Placeholders.call(layout::Layers.call(group, edges), edges))
    placement = layout::Coordinates.call(graph, boxes)
    [described_class.call(placement, boxes, relationships), described_class.frames_for(placement, boxes), placement]
  end

  def line_for(lines, from, to)
    lines.find { |line| line.relationship.from_table == from && line.relationship.to_table == to }
  end

  def corners(line)
    line.points.map { |point| [point.x, point.y] }
  end

  context "with a child below its parent" do
    let(:laid_out) { lay_out({ "users" => %w[id], "orders" => %w[id users_id] }, [relationship("orders", "users")]) }
    let(:line) { laid_out[0].first }
    let(:users) { laid_out[1]["users"] }
    let(:orders) { laid_out[1]["orders"] }

    it "starts on the child's side, at the foreign key's row" do
      expect(line.points.first.y).to eq(orders.row_y("users_id"))
      expect([orders.left, orders.right]).to include(line.points.first.x)
    end

    it "ends in the middle of the parent's bottom edge" do
      expect(corners(line).last).to eq([users.center, users.bottom])
    end

    it "goes out to a lane, up to the gap, across, then up" do
      lane = orders.right + described_class::Lanes::LANE_GAP
      gap_middle = users.bottom + ((orders.top - users.bottom) / 2.0)
      expect(corners(line)).to eq(
        [[orders.right, orders.row_y("users_id")], [lane, orders.row_y("users_id")],
         [lane, gap_middle], [users.center, gap_middle], [users.center, users.bottom]]
      )
    end
  end

  it "spreads ports along the parent's edge, in the order the lines arrive" do
    lines, frames = lay_out(
      { "parent" => %w[id], "left" => %w[id parent_id], "right" => %w[id parent_id] },
      [relationship("left", "parent"), relationship("right", "parent")]
    )
    parent = frames["parent"]
    expect(line_for(lines, "left", "parent").points.last.x).to eq(parent.left + (parent.box.width / 3.0))
    expect(line_for(lines, "right", "parent").points.last.x).to eq(parent.left + (parent.box.width * 2 / 3.0))
  end

  it "draws a self-reference as a loop from the foreign key's row to the referenced row" do
    lines, frames = lay_out({ "employees" => %w[id name employees_id] }, [relationship("employees", "employees")])
    employees = frames["employees"]
    loop_corners = corners(lines.first)
    lane = employees.right + described_class::Lanes::LANE_GAP
    expect(loop_corners).to eq(
      [[employees.right, employees.row_y("employees_id")], [lane, employees.row_y("employees_id")],
       [lane, employees.row_y("id")], [employees.right, employees.row_y("id")]]
    )
  end

  it "ignores self-references to tables in other groups" do
    lines, = lay_out({ "users" => %w[id] }, [relationship("employees", "employees")])
    expect(lines).to be_empty
  end

  context "with the whole pipeline on a small shop schema" do
    let(:laid_out) do
      lay_out(
        {
          "order_items" => %w[id orders_id products_id quantity], "orders" => %w[id users_id placed_at],
          "organizations" => %w[id users_id name], "products" => %w[id name price],
          "reviews" => %w[id users_id products_id body], "users" => %w[id email organizations_id users_id]
        },
        [
          relationship("order_items", "orders"), relationship("order_items", "products"),
          relationship("orders", "users"), relationship("organizations", "users"),
          relationship("reviews", "users"), relationship("reviews", "products"),
          relationship("users", "organizations"), relationship("users", "users")
        ]
      )
    end
    let(:lines) { laid_out[0] }
    let(:frames) { laid_out[1] }
    let(:placement) { laid_out[2] }

    def segments(line)
      line.points.each_cons(2)
    end

    # Whether a segment runs through the inside of a box (touching its edge
    # is allowed).
    def through?(frame, (from, to))
      left, right = [from.x, to.x].minmax
      top, bottom = [from.y, to.y].minmax
      left < frame.right && right > frame.left && top < frame.bottom && bottom > frame.top
    end

    it "draws one line per relationship" do
      expect(lines.size).to eq(8)
    end

    it "only uses horizontal and vertical segments" do
      lines.each do |line|
        segments(line).each { |from, to| expect(from.x == to.x || from.y == to.y).to be(true) }
      end
    end

    it "never runs a line through a box" do
      lines.each do |line|
        frames.each_value do |frame|
          segments(line).each { |segment| expect(through?(frame, segment)).to be(false) }
        end
      end
    end

    it "turns every lane within half the gap beside its box" do
      half_gap = Hipparchus::Layout::Spacing.new.node_gap / 2.0
      lines.each do |line|
        side, lane = line.points.first(2)
        expect((lane.x - side.x).abs).to be_between(0, half_gap).exclusive
      end
    end

    it "runs a long edge through its placeholder" do
      placeholder = placement.horizontal_center.keys.find { |node| node.is_a?(Hipparchus::Layout::Placeholder) }
      band_top = placement.layer_tops[placeholder.layer]
      band_bottom = band_top + placement.layer_heights[placeholder.layer]
      crossing = segments(line_for(lines, "order_items", "products")).find do |from, to|
        from.x == to.x && [from.y, to.y].min <= band_top && [from.y, to.y].max >= band_bottom
      end
      expect(crossing&.first&.x).to eq(placement.horizontal_center[placeholder])
    end

    it "starts a flipped edge at its child's foreign key and ends on the parent's top edge" do
      line = line_for(lines, "organizations", "users")
      expect(line.points.first.y).to eq(frames["organizations"].row_y("users_id"))
      expect(line.points.last.y).to eq(frames["users"].top)
    end
  end

  describe "Lanes.order" do
    def request(key, y_position, direction)
      described_class::Lanes::LaneRequest.new(key: key, rows: [y_position], direction: direction)
    end

    it "puts lines going up first, top row nearest, then lines going down, bottom row nearest, then loops" do
      requests = [request(:loop, 10, :loop), request(:low_down, 50, :down), request(:low_up, 50, :up),
                  request(:high_down, 20, :down), request(:high_up, 20, :up)]
      expect(described_class::Lanes.order(requests).map(&:key)).to eq(%i[high_up low_up low_down high_down loop])
    end
  end

  describe "Tracks.call" do
    it "shares a track between jogs that don't overlap" do
      expect(described_class::Tracks.call([[0, 10], [30, 20], [5, 15]])).to eq([0, 0, 1])
    end

    it "puts a jog above another whose lower vertical shares its upper x" do
      # The second comes down at x = 50, where the first goes on down.
      expect(described_class::Tracks.call([[0, 50], [50, 100]])).to eq([1, 0])
    end

    it "still finishes when two jogs each need to be above the other" do
      expect(described_class::Tracks.call([[10, 20], [20, 10]]).sort).to eq([0, 1])
    end
  end
end
