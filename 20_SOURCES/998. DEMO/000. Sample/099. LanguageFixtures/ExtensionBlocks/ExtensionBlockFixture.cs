// Parser-only C# 14 fixture. Not compiled into any product or test assembly.
namespace Dreamine.Ontology.LanguageFixtures;

/// <summary>Supplies extension-block syntax to the repository scanner regression.</summary>
internal static class ExtensionBlockFixture
{
    extension(string)
    {
        /// <summary>Provides a named extension member without runtime behavior.</summary>
        public static void Mark() { }
    }
}
