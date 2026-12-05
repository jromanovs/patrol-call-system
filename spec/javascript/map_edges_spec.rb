require "rails_helper"

# #168: where the label of a mark outside the map stands at its edge, and
# where its arrow points, run by Node from the page's own module.
RSpec.describe "MapEdges" do
  include NodeScript

  def edge(point, inset = 16) = node("map/edges.js", "console.log(JSON.stringify(edge(sent.point, sent.size, sent.inset) ?? null))",
                                     { point:, size: { width: 400, height: 300 }, inset: })

  it "puts no label for a mark inside the map, the strip along its edge included" do
    expect([ edge(x: 100, y: 100), edge(x: 390, y: 290) ]).to eq([ nil, nil ])
  end

  it "puts the label where the line from the middle to the mark meets the edge, its arrow along that line",
     :aggregate_failures do
    expect(edge(x: 500, y: -100)).to eq("x" => 361, "y" => 16, "angle" => 50)
    expect(edge(x: 200, y: 1000)).to eq("x" => 200, "y" => 284, "angle" => 180)
    expect(edge(x: -50, y: 150)).to eq("x" => 16, "y" => 150, "angle" => 270)
  end

  # The buttons of the map take wider strips at some edges (map_controller.js, room).
  it "keeps the label out of the strip each edge keeps clear" do
    expect(edge({ x: 1000, y: 150 }, { top: 16, right: 60, bottom: 16, left: 16 })).to eq("x" => 340, "y" => 150, "angle" => 90)
  end

  # A label stands whole inside the map: from its point inwards along an edge.
  it "says which way the label stands from its point", :aggregate_failures do
    expect(node("map/edges.js", "console.log(JSON.stringify(sent.points.map((point) => standing(point, sent.size, 16))))",
                { points: [ { x: 384, y: 150 }, { x: 16, y: 16 }, { x: 200, y: 284 } ], size: { width: 400, height: 300 } }))
      .to eq([ { "x" => -100, "y" => -50 }, { "x" => 0, "y" => 0 }, { "x" => -50, "y" => -100 } ])
  end

  # #168: the details of a mark open in a box the map keeps out of the strips
  # under its buttons; the map moves by as much as the box is in them.
  it "says how far the map moves so that a box stands clear of the strips along the edges", :aggregate_failures do
    move = ->(box) { node("map/edges.js", "console.log(JSON.stringify(clearance(sent.box, sent.size, sent.room)))",
                          { box:, size: { width: 800, height: 600 }, room: { top: 60, right: 16, bottom: 40, left: 16 } }) }

    expect(move.call(left: 300, top: 100, right: 500, bottom: 300)).to eq("x" => 0, "y" => 0)
    expect(move.call(left: 300, top: 20, right: 500, bottom: 200)).to eq("x" => 0, "y" => 40)
    expect(move.call(left: 600, top: 300, right: 790, bottom: 590)).to eq("x" => -6, "y" => -30)
  end
end
