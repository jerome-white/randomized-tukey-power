# Draw the replication's versions of Figures 1 and 2 of the paper from
# the averages over runs (issue #20). See README.md.

using ArgParse
using CairoMakie
using CSV
using DataFrames
using Logging
using Printf

"""How one test is drawn: its label, colour and line style."""
Base.@kwdef struct Style
    label::String
    color::Symbol
    linestyle::Symbol
end

function parse_cli(args)
    s = ArgParseSettings(description = "Draw Figures 1 and 2.")
    @add_arg_table! s begin
        "--averages"
        help = "CSV written by average.jl"
        required = true
        arg_type = String

        "--max-step"
        help = "Largest effect step drawn in Figure 2"
        required = true
        arg_type = Float64

        "--margin"
        help = "Number of Monte Carlo errors in the error bars of Figure 1"
        required = true
        arg_type = Float64

        "--fwer-max"
        help = "Top of the FWER axis of Figure 1; taller bars are cut"
        required = true
        arg_type = Float64

        "--figure1"
        help = "File for Figure 1; its extension sets the format"
        required = true
        arg_type = String

        "--figure2"
        help = "File for Figure 2; its extension sets the format"
        required = true
        arg_type = String
    end

    return parse_args(args, s)
end

"""The tests in the order of the authors' plotting scripts, labelled as
they label them. Colour marks the correction, line style the test."""
function styles()
    return [
        "UnadjustedTTest" => Style(
            label = "unadjusted t-test",
            color = :gray50,
            linestyle = :solid,
        ),
        "BonferroniTTest" => Style(
            label = "t-test + bonferroni",
            color = :royalblue,
            linestyle = :solid,
        ),
        "HolmTTest" => Style(
            label = "t-test + holm",
            color = :darkorange,
            linestyle = :solid,
        ),
        "BHTTest" => Style(
            label = "t-test + bh",
            color = :seagreen,
            linestyle = :solid,
        ),
        "BYTTest" => Style(
            label = "t-test + by",
            color = :mediumpurple,
            linestyle = :solid,
        ),
        "UnadjustedWilcoxon" => Style(
            label = "unadjusted wilcoxon",
            color = :gray50,
            linestyle = :dash,
        ),
        "BonferroniWilcoxon" => Style(
            label = "wilcoxon + bonferroni",
            color = :royalblue,
            linestyle = :dash,
        ),
        "HolmWilcoxon" => Style(
            label = "wilcoxon + holm",
            color = :darkorange,
            linestyle = :dash,
        ),
        "BHWilcoxon" => Style(
            label = "wilcoxon + bh",
            color = :seagreen,
            linestyle = :dash,
        ),
        "BYWilcoxon" => Style(
            label = "wilcoxon + by",
            color = :mediumpurple,
            linestyle = :dash,
        ),
        "Tukey" => Style(
            label = "randomised TukeyHSD",
            color = :deeppink,
            linestyle = :solid,
        ),
        "ANOVA" => Style(
            label = "ANOVA + TukeyHSD",
            color = :firebrick,
            linestyle = :dashdot,
        ),
    ]
end

"""A 3 by 3 grid of axes: systems down, topics across, labelled as the
paper labels them."""
function grid_axes(figure, systems_run, topics_run, ylabel, xlabel)
    axes = Dict{Tuple{Int,Int},Axis}()
    for (i, systems) in enumerate(systems_run)
        for (j, topics) in enumerate(topics_run)
            hypotheses = systems * (systems - 1) / 2
            axes[(systems, topics)] = Axis(
                figure[i, j];
                title = i == 1 ? "$topics topics" : "",
                ylabel = j == 1 ? ylabel : "",
                xlabel = i == length(systems_run) ? xlabel : "",
            )
            if j == length(topics_run)
                Label(
                    figure[i, j+1],
                    "m = $systems systems (k = $(round(Int, hypotheses)))";
                    rotation = -pi / 2,
                    tellheight = false,
                )
            end
        end
    end
    linkaxes!(values(axes)...)

    return axes
end

"""Figure 1: the FWER of each test at step 0, with error bars of the
given number of Monte Carlo errors, against alpha. The axis stops at the
given top, as the paper's does; a taller bar is cut there, without its
error bar, and its value is written on it."""
function figure1(averages, margin, fwer_max)
    alpha = only(unique(averages.alpha))
    at0 = filter(x -> x.step == 0, averages)
    systems_run = sort(unique(at0.systems))
    topics_run = sort(unique(at0.topics))
    order = styles()

    figure = Figure(size = (1200, 900))
    axes = grid_axes(figure, systems_run, topics_run, "FWER", "")
    for ((systems, topics), axis) in axes
        cell = filter(x -> x.systems == systems && x.topics == topics, at0)
        for (k, (test, style)) in enumerate(order)
            row = only(eachrow(filter(x -> x.test == test, cell)))
            if row.mean > fwer_max
                barplot!(axis, [k], [fwer_max]; color = style.color)
                text!(
                    axis,
                    k,
                    0.97 * fwer_max;
                    text = @sprintf("%.2f", row.mean),
                    rotation = pi / 2,
                    align = (:right, :center),
                    color = :white,
                    fontsize = 11,
                )
            else
                barplot!(axis, [k], [row.mean]; color = style.color)
                errorbars!(
                    axis,
                    [k],
                    [row.mean],
                    [margin * row.mc_error];
                    color = :black,
                    whiskerwidth = 6,
                )
            end
        end
        hlines!(axis, [alpha]; color = :black, linestyle = :dot)
        axis.xticks = (1:length(order), [x.second.label for x in order])
        axis.xticklabelrotation = pi / 3
        axis.xticklabelsvisible = systems == last(systems_run)
        axis.yticks = sort(unique(vcat(collect(0.02:0.02:fwer_max), alpha)))
    end
    ylims!(first(values(axes)), 0, fwer_max)

    return figure
end

"""The rates of one test, ordered by systems, topics and step."""
function rates_of(rows, test)
    one = filter(x -> x.test == test, rows)

    return sort(one, [:systems, :topics, :step]).mean
end

"""Figure 2: the complete power of each test against the effect step, up
to the largest step drawn. The unadjusted tests are left out: their
complete power is that of Benjamini-Hochberg, which this checks."""
function figure2(averages, max_step)
    drawn = filter(x -> 0 < x.step <= max_step + 1e-9, averages)
    systems_run = sort(unique(drawn.systems))
    topics_run = sort(unique(drawn.topics))

    hidden = [
        "UnadjustedTTest" => "BHTTest",
        "UnadjustedWilcoxon" => "BHWilcoxon",
    ]
    for (unadjusted, bh) in hidden
        if rates_of(drawn, unadjusted) != rates_of(drawn, bh)
            msg = "$unadjusted differs from $bh; it cannot be left out"
            throw(ErrorException(msg))
        end
    end
    order = filter(x -> !(x.first in first.(hidden)), styles())

    figure = Figure(size = (1200, 1000))
    axes = grid_axes(
        figure,
        systems_run,
        topics_run,
        "Complete power",
        "Effect size",
    )
    for ((systems, topics), axis) in axes
        cell = filter(x -> x.systems == systems && x.topics == topics, drawn)
        for (test, style) in order
            curve = sort(filter(x -> x.test == test, cell), :step)
            lines!(
                axis,
                curve.step,
                curve.mean;
                color = style.color,
                linestyle = style.linestyle,
                label = style.label,
            )
        end
    end
    limits!(first(values(axes)), 0, max_step + 1e-9, 0, 1)
    for axis in values(axes)
        axis.xticks = 0:0.05:max_step
    end
    Legend(
        figure[0, 1:length(topics_run)],
        first(values(axes));
        orientation = :horizontal,
        nbanks = 3,
        tellheight = true,
    )
    Label(
        figure[end+1, 1:length(topics_run)],
        "The unadjusted t-test and Wilcoxon are not drawn: their " *
        "complete power equals that of the same test with BH at every step.";
        fontsize = 14,
        tellwidth = false,
    )

    return figure
end

function main(
    path::AbstractString,
    max_step::Float64,
    margin::Float64,
    fwer_max::Float64,
    figure1_path::AbstractString,
    figure2_path::AbstractString,
)
    averages = DataFrame(CSV.File(path))
    save(figure1_path, figure1(averages, margin, fwer_max))
    save(figure2_path, figure2(averages, max_step))

    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        @info "wrote $figure1_path and $figure2_path"
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    parsed = parse_cli(ARGS)
    main(
        parsed["averages"],
        parsed["max-step"],
        parsed["margin"],
        parsed["fwer-max"],
        parsed["figure1"],
        parsed["figure2"],
    )
end
