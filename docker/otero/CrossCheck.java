import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.List;
import org.irlab.ecir25.nhst.RandomisedTukeyHSD;
import org.jblas.DoubleMatrix;

/*
 * Cross-check of the authors' randomized Tukey HSD against the library
 * (issue #19), step 2 of 3: the authors' p-values on the same matrix.
 *
 *     java CrossCheck MATRIX_CSV PERMUTATIONS
 *
 * Reads the matrix written by scripts/crosscheck/matrix.jl (topics in rows,
 * systems in columns, one header line of system names) and prints one line
 * per pair of systems. Pairs come in the authors' order: (i, j) for i < j.
 */
public final class CrossCheck {

  public static void main(String[] args) throws Exception {
    if (args.length != 2) {
      throw new IllegalArgumentException(
          "usage: CrossCheck MATRIX_CSV PERMUTATIONS");
    }

    List<String> lines = Files.readAllLines(Path.of(args[0]));
    int permutations = Integer.parseInt(args[1]);
    String[] systems = lines.get(0).split(",");
    double[][] scores = new double[lines.size() - 1][];
    for (int r = 1; r < lines.size(); r++) {
      scores[r - 1] = Arrays.stream(lines.get(r).split(","))
                            .mapToDouble(Double::parseDouble)
                            .toArray();
    }

    long start = System.nanoTime();
    double[] pvalues = new RandomisedTukeyHSD(permutations)
        .test(new DoubleMatrix(scores));
    double seconds = (System.nanoTime() - start) / 1e9;

    System.out.println("system1,system2,pvalue");
    int k = 0;
    for (int i = 0; i < systems.length; i++) {
      for (int j = i + 1; j < systems.length; j++) {
        System.out.println(systems[i] + "," + systems[j] + "," + pvalues[k]);
        k++;
      }
    }
    System.err.printf("authors: %d permutations in %.1f s%n",
                      permutations, seconds);
  }
}
