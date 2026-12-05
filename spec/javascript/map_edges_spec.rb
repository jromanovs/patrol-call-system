require "rails_helper"

# #168: where the label of a mark outside the map stands at its edge, and
# where its arrow points, run by Node from the page's own module.
RSpec.describe "MapEdges" do
  include NodeScript

  def edge(point) = node("map/edges.js", "console.log(JSON.stringify(edge(sent.point, sent.size, 16) ?? null))",
                         { point:, size: { width: 400, height: 300 } })

  it "puts no label for a mark inside the map, the strip along its edge included" do
    expect([ edge(x: 100, y: 100), edge(x: 390, y: 290) ]).to eq([ nil, nil ])
  end

  it "puts the label where the line from the middle to the mark meets the edge, its arrow along that line",
     :aggregate_failures do
    expect(edge(x: 500, y: -100)).to eq("x" => 361, "y" => 16, "angle" => 50)
    expect(edge(x: 200, y: 1000)).to eq("x" => 200, "y" => 284, "angle" => 180)
    expect(edge(x: -50, y: 150)).to eq("x" => 16, "y" => 150, "angle" => 270)
  end
end
