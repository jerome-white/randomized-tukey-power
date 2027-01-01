# Draw a power measure of the randomized Tukey HSD and its competitors
# against the effect step, from measures.jl's output (issues #39 and
# #40). See README.md.

using ArgParse
using CairoMakie
using CSV
using DataFrames
using Logging

function parse_cli(args)
    s = ArgParseSettings(description = "Draw a power measure by step.")
    @add_arg_table! s begin
        "--measures"
        help = "measures.csv written by measures.jl"
        required = true
        arg_type = String

        "--metric"
        help = "The metric whose cells to draw, as the records name it"
        required = true
        arg_type = String

        "--measure"
        help = "The measure to draw: any, per_pair or complete"
        required = true
        arg_type = String

        "--max-step"
        help = "Largest effect step drawn"
        required = true
        arg_type = Float64

        "--figure"
        help = "File for the figure; its extension sets the format"
        required = true
        arg_type = String
    end

    return parse_args(args, s)
end

"""The randomized Tukey HSD and its four competitors, as drawn: label,
colour and line style, the colours as in the replication's figures."""
function styles()
    return [
        "Tukey" => ("randomised TukeyHSD", :deeppink, :solid),
        "HolmTTest" => ("t-test + holm", :darkorange, :solid),
        "BonferroniTTest" => ("t-test + bonferroni", :royalblue, :solid),
        "HolmWilcoxon" => ("wilcoxon + holm", :darkorange, :dash),
        "BHWilcoxon" => ("wilcoxon + bh", :seagreen, :dash),
    ]
end

labels = Dict(
    "any" => "Any-pair power",
    "per_pair" => "Per-pair power",
    "complete" => "Complete power",
)

"""A grid of axes, systems down and topics across, as the paper lays out
its figures."""
function grid_axes(figure::Figure, systems::Vector, topics::Vector, ylabel)
    axes = Dict{Tuple{Int,Int},Axis}()
    for (i, m) in enumerate(systems)
        for (j, n) in enumerate(topics)
            axes[(m, n)] = Axis(
                figure[i, j];
                title = i == 1 ? "$n topics" : "",
                ylabel = j == 1 ? ylabel : "",
                xlabel = i == length(systems) ? "Effect size" : "",
            )
            if j == length(topics)
                k = round(Int, m * (m - 1) / 2)
                Label(
                    figure[i, j+1],
                    "m = $m systems (k = $k)";
                    rotation = -pi / 2,
                    tellheight = false,
                )
            end
        end
    end
    linkaxes!(values(axes)...)

    return axes
end

function draw(
    measures::DataFrame,
    metric::AbstractString,
    measure::AbstractString,
    max_step::Real,
)
    tests = first.(styles())
    drawn = filter(
        x -> x.metric == metric &&
             x.measure == measure &&
             ismissing(x.distance) &&
             x.test in tests &&
             0 < x.step <= max_step + 1e-9,
        measures,
    )
    systems = sort(unique(drawn.systems))
    topics = sort(unique(drawn.topics))

    figure = Figure(size = (1200, 1000))
    axes = grid_axes(figure, systems, topics, labels[measure])
    for ((m, n), axis) in axes
        cell = filter(x -> x.systems == m && x.topics == n, drawn)
        for (test, (label, color, linestyle)) in styles()
            # Lines join steps in order, so the steps are sorted here.
            curve = sort(filter(x -> x.test == test, cell), :step)
            lines!(
                axis,
                curve.step,
                curve.mean;
                color = color,
                linestyle = linestyle,
                label = label,
            )
        end
        axis.xticks = 0:0.05:max_step
    end
    limits!(first(values(axes)), 0, max_step + 1e-9, 0, 1)
    Legend(
        figure[0, 1:length(topics)],
        first(values(axes));
        orientation = :horizontal,
        tellheight = true,
    )

    return figure
end

function main(parsed::AbstractDict)
    measures = DataFrame(CSV.File(parsed["measures"]))
    figure = draw(
        measures,
        parsed["metric"],
        parsed["measure"],
        parsed["max-step"],
    )
    save(parsed["figure"], figure)

    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        @info "wrote $(parsed["figure"])"
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    main(parse_cli(ARGS))
end
