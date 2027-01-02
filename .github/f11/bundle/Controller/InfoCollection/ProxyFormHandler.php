<?php

declare(strict_types=1);

namespace Netgen\Bundle\SiteBundle\Controller\InfoCollection;

use eZ\Publish\API\Repository\ContentTypeService;
use Netgen\Bundle\EzPlatformSiteApiBundle\View\ContentView;
use Netgen\Bundle\InformationCollectionBundle\EzPlatform\RepositoryForms\InformationCollectionMapper;
use Netgen\Bundle\InformationCollectionBundle\EzPlatform\RepositoryForms\InformationCollectionType;
use Netgen\Bundle\SiteBundle\Controller\Controller;
use Netgen\Bundle\SiteBundle\InfoCollection\HoneypotType;
use Netgen\Bundle\SiteBundle\InfoCollection\RefererResolver;
use Netgen\EzPlatformSiteApi\API\Values\Content;
use Netgen\EzPlatformSiteApi\API\Values\Location;
use Netgen\InformationCollection\API\Events;
use Netgen\InformationCollection\API\Service\CaptchaService;
use Netgen\InformationCollection\API\Value\Event\InformationCollected;
use Psr\Log\LoggerInterface;
use Psr\Log\NullLogger;
use RuntimeException;
use Symfony\Component\Form\FormError;
use Symfony\Component\Form\FormFactoryInterface;
use Symfony\Component\Form\FormInterface;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\RequestStack;
use Symfony\Component\HttpKernel\Exception\NotFoundHttpException;
use Symfony\Contracts\EventDispatcher\EventDispatcherInterface;

use function trim;

/**
 * Handles the forms of content that collects information. It has no route of its own: the settings of a content view
 * name it as the controller, and it reads the data from the main request.
 */
final class ProxyFormHandler extends Controller
{
    /**
     * @var \Symfony\Component\HttpFoundation\RequestStack
     */
    private $requestStack;

    /**
     * @var \Netgen\InformationCollection\API\Service\CaptchaService
     */
    private $captchaService;

    /**
     * @var \Symfony\Component\Form\FormFactoryInterface
     */
    private $formFactory;

    /**
     * @var \eZ\Publish\API\Repository\ContentTypeService
     */
    private $contentTypeService;

    /**
     * @var \Symfony\Contracts\EventDispatcher\EventDispatcherInterface
     */
    private $eventDispatcher;

    /**
     * @var \Netgen\Bundle\SiteBundle\InfoCollection\RefererResolver
     */
    private $refererResolver;

    /**
     * @var \Psr\Log\LoggerInterface
     */
    private $logger;

    public function __construct(
        RequestStack $requestStack,
        CaptchaService $captchaService,
        FormFactoryInterface $formFactory,
        ContentTypeService $contentTypeService,
        EventDispatcherInterface $eventDispatcher,
        RefererResolver $refererResolver,
        ?LoggerInterface $logger = null
    ) {
        $this->requestStack = $requestStack;
        $this->captchaService = $captchaService;
        $this->formFactory = $formFactory;
        $this->contentTypeService = $contentTypeService;
        $this->eventDispatcher = $eventDispatcher;
        $this->refererResolver = $refererResolver;
        $this->logger = $logger ?? new NullLogger();
    }

    public function __invoke(ContentView $view): ContentView
    {
        $request = $this->requestStack->getMainRequest();
        if ($request === null) {
            throw new RuntimeException('A form can only be shown while a request is handled.');
        }

        $location = $view->getSiteLocation();
        if ($location === null) {
            throw new NotFoundHttpException('The form has no location.');
        }

        $refererLocationId = $view->hasParameter('refererLocationId') ? $view->getParameter('refererLocationId') : null;

        $view->addParameters(
            $this->collectInformation($view->getSiteContent(), $location, $request) + [
                'referer' => $this->refererResolver->getReferer(
                    $refererLocationId !== null ? (int) $refererLocationId : null
                ),
            ]
        );

        $view->setCacheEnabled(false);

        return $view;
    }

    /**
     * @return array<string, mixed>
     */
    private function collectInformation(Content $content, Location $location, Request $request): array
    {
        $honeypot = $this->getText($content, 'honeypot_field_name');
        $form = $this->buildInformationForm($content, $location, $honeypot);
        $captcha = $this->captchaService->getCaptcha($location->innerLocation);

        $form->handleRequest($request);

        $isCollected = false;

        if ($form->isSubmitted()) {
            if (!$captcha->isValid($request)) {
                $this->logger->notice('A form was not accepted: the captcha is not valid.', ['content' => $content->id]);
                $form->addError(new FormError('Captcha failed'));
            }

            if ($form->isValid()) {
                // The sender of a filled honeypot gets the normal answer, but nothing is stored or sent
                if (!$this->isHoneypotFilled($form, $honeypot)) {
                    $this->eventDispatcher->dispatch(
                        new InformationCollected($form->getData(), [], ['form' => $form]),
                        Events::INFORMATION_COLLECTED
                    );
                }

                // An action adds an error when something of the visitor was lost, such as a file that could not be sent
                $isCollected = $form->isValid();
            }
        }

        return [
            'is_collected' => $isCollected,
            'form' => $form->createView(),
        ];
    }

    /**
     * The form as the information collection bundle makes it, with the field that the form's content names as its honeypot.
     *
     * The field is added before the form gets its data, because the bundle's form does not take another field later.
     */
    private function buildInformationForm(Content $content, Location $location, string $honeypot): FormInterface
    {
        $innerContent = $content->innerContent;
        $contentType = $this->contentTypeService->loadContentType($innerContent->contentInfo->contentTypeId);
        $builder = $this->formFactory->createBuilder(
            InformationCollectionType::class,
            (new InformationCollectionMapper())->mapToFormData($innerContent, $location->innerLocation, $contentType),
            [
                'languageCode' => $innerContent->contentInfo->mainLanguageCode,
                'mainLanguageCode' => $innerContent->contentInfo->mainLanguageCode,
            ]
        );

        if ($honeypot !== '' && !$builder->has($honeypot)) {
            $builder->add(
                $honeypot,
                HoneypotType::class,
                [
                    'mapped' => false,
                    'required' => false,
                    'label' => $this->getText($content, 'honeypot_field_label'),
                ]
            );
        }

        return $builder->getForm();
    }

    private function isHoneypotFilled(FormInterface $form, string $honeypot): bool
    {
        // A field of the same name that visitors see is no honeypot
        if ($honeypot === '' || !$form->get($honeypot)->getConfig()->getType()->getInnerType() instanceof HoneypotType) {
            return false;
        }

        $value = $form->get($honeypot)->get('value')->getData();

        return $value !== null && (string) $value !== '';
    }

    private function getText(Content $content, string $identifier): string
    {
        return $content->hasField($identifier) ? trim((string) $content->getFieldValue($identifier)) : '';
    }
}
